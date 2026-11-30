ARG PYTHON_IMAGE=python:3.11-trixie@sha256:1829edfddfa93b381f575e89221003055b9a0b6cf03dfe786edd798bb6817e83
ARG APP_ENV=prod

FROM golang:1.27.4-trixie@sha256:430985542100b871e108ccc00e8dcc5eef08ca14ee5825e98ebf563d8ffec4ee AS pixlet-source
WORKDIR /src/pixlet
ADD --checksum=sha256:6ea587a745c51a8198b88fcafc9038bebac1bdbab9eb03784c97c54c020a8d0e https://codeload.github.com/tidbyt/pixlet/tar.gz/c29059778792f1731822098aeb71f9bf5567b38b /tmp/pixlet.tar.gz
RUN tar -xzf /tmp/pixlet.tar.gz --strip-components=1

FROM node:22-bookworm-slim@sha256:be979e5523c76fa4d5ca4ebd3099078f220aa47ec39c48ad5b5df9314debd6eb AS pixlet-ui
WORKDIR /src/pixlet
COPY --from=pixlet-source /src/pixlet/ ./
RUN npm ci --legacy-peer-deps --no-audit --no-fund && npm run build

FROM pixlet-source AS pixlet-build
ENV GOTOOLCHAIN=local GOMAXPROCS=2
RUN apt-get update && apt-get install -y --no-install-recommends libwebp-dev
COPY plugins/pixlet/go.mod plugins/pixlet/go.sum ./
RUN go mod download && go mod verify
COPY --from=pixlet-ui /src/pixlet/dist/ ./dist/
RUN go build -p 2 -tags netgo,osusergo -mod=readonly -trimpath \
    -ldflags='-s -extldflags "-static -lsharpyuv -lm" -X tidbyt.dev/pixlet/cmd.Version=v0.34.0' -o /out/pixlet .

FROM ${PYTHON_IMAGE} AS base
WORKDIR /project
ENV PATH="/venv/bin:${PATH}" PIP_NO_CACHE_DIR=1
# Preserve the official Meltano image's database adapters on the current Python patch.
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get -y upgrade \
    && apt-get install -y --no-install-recommends build-essential freetds-bin freetds-dev git \
       libkrb5-dev libssl-dev tdsodbc unixodbc unixodbc-dev \
    && /usr/local/bin/python -m pip install --upgrade pip==26.3 setuptools==84.2.1 wheel==0.48.0 uv==0.13.10 \
    && uv venv /venv \
    && uv pip install --python /venv/bin/python "meltano[azure,gcs,mssql,postgres,psycopg2,s3]==3.9.5" uv==0.13.10 \
    && uv pip check --python /venv/bin/python
# Install base Meltano plugins
COPY ./meltano.yml .
COPY ./plugins/utilities/ ./plugins/utilities/
COPY ./plugins/singer/ ./plugins/singer/
COPY ./plugins/plugins.meltano.yml ./plugins/plugins.meltano.yml

# Prod: Install loaders and Airflow
FROM base as prod-preinstall
RUN meltano --log-level=debug install
COPY plugins/airflow/security-requirements.txt /tmp/airflow-security.txt
RUN uv pip install --python .meltano/utilities/airflow/venv/bin/python -r /tmp/airflow-security.txt \
    && uv pip check --python .meltano/utilities/airflow/venv/bin/python
COPY plugins/airflow/bash_only_policy.py /tmp/bash_only_policy.py
RUN .meltano/utilities/airflow/venv/bin/python /tmp/bash_only_policy.py

# Dev: Only install loaders, not Airflow
FROM base as dev-preinstall
RUN meltano --log-level=debug install loaders

FROM ${APP_ENV}-preinstall as install

# Copy apps
COPY ./apps/ ./apps/

# Install apt packages for apps
RUN cat ./apps/**/apt-packages.txt | sort | uniq > ./apps/apt-packages.txt
RUN xargs -a apps/apt-packages.txt apt-get install -y

# Install Meltano plugins for apps
RUN meltano --log-level=debug install extractors

# Copy remaining project files
COPY . .

COPY --from=pixlet-build /out/pixlet /usr/local/bin/pixlet
RUN apt-get purge -y openssh-client && uv cache clean && rm -rf /var/lib/apt/lists/*

# Don't allow changes to containerized project files
ENV MELTANO_PROJECT_READONLY 1

ENTRYPOINT ["meltano"]
CMD ["invoke", "airflow", "scheduler"]
