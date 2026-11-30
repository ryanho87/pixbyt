ARG MELTANO_IMAGE=meltano/meltano:v3.9.5-python3.11@sha256:4ef1e6dd5dd1e32786ad3ba1325fc35d94eec89824af59ff9790b7bfa6043e4a
ARG APP_ENV=prod

FROM $MELTANO_IMAGE as base

WORKDIR /project

ARG TARGETOS=linux
ARG TARGETARCH=amd64

RUN apt-get update && apt-get install -y --no-install-recommends curl

ARG PIXLET_VERSION=0.34.0
COPY plugins/pixlet-checksums.txt /tmp/pixlet-checksums.txt
RUN set -eu; archive="pixlet_${PIXLET_VERSION}_${TARGETOS}_${TARGETARCH}.tar.gz"; \
    cd /tmp; curl -fsSLo "$archive" "https://github.com/tidbyt/pixlet/releases/download/v${PIXLET_VERSION}/$archive"; \
    grep "  $archive$" pixlet-checksums.txt | sha256sum --check --strict; \
    tar -xzf "$archive" -C /usr/local/bin pixlet; chmod 0755 /usr/local/bin/pixlet; \
    rm "$archive" pixlet-checksums.txt

# Install base Meltano plugins
COPY ./meltano.yml .
COPY ./plugins/utilities/ ./plugins/utilities/
COPY ./plugins/plugins.meltano.yml ./plugins/plugins.meltano.yml

# Prod: Install loaders and Airflow
FROM base as prod-preinstall
RUN meltano --log-level=debug install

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

# Don't allow changes to containerized project files
ENV MELTANO_PROJECT_READONLY 1

ENTRYPOINT ["meltano"]
CMD ["invoke", "airflow", "scheduler"]
