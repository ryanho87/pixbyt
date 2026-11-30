ARG MELTANO_IMAGE=meltano/meltano:v3.9.5-python3.11@sha256:4ef1e6dd5dd1e32786ad3ba1325fc35d94eec89824af59ff9790b7bfa6043e4a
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

FROM $MELTANO_IMAGE AS base
WORKDIR /project
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get -y upgrade
# Install base Meltano plugins
COPY ./meltano.yml .
COPY ./plugins/utilities/ ./plugins/utilities/
COPY ./plugins/plugins.meltano.yml ./plugins/plugins.meltano.yml

# Prod: Install loaders and Airflow
FROM base as prod-preinstall
RUN meltano --log-level=debug install
COPY plugins/airflow/security-requirements.txt /tmp/airflow-security.txt
RUN uv pip install --python .meltano/utilities/airflow/venv/bin/python -r /tmp/airflow-security.txt \
    && uv pip check --python .meltano/utilities/airflow/venv/bin/python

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

# Don't allow changes to containerized project files
ENV MELTANO_PROJECT_READONLY 1

ENTRYPOINT ["meltano"]
CMD ["invoke", "airflow", "scheduler"]
