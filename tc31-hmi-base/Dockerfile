FROM debian:trixie-slim

RUN apt-get update \
    && apt-get install --yes --no-install-recommends \
    curl \
    ca-certificates \
    procps

RUN --mount=type=secret,id=apt \
    curl --fail --netrc-file "/run/secrets/apt" \
    -o /usr/share/keyrings/bhf.asc \
    https://deb.beckhoff.com/repo.pub

RUN rm /etc/apt/sources.list.d/debian.sources
COPY ./apt-config/bhf.list ./apt-config/debian.sources.list /etc/apt/sources.list.d/

ARG EXTRA_PACKAGES=""

RUN --mount=type=secret,id=apt \
    apt-get -o "Dir::Etc::netrc=/run/secrets/apt" update \
    && apt-get -o "Dir::Etc::netrc=/run/secrets/apt" install --yes --no-install-recommends \
       ${EXTRA_PACKAGES} \
    && rm -rf /var/lib/apt/lists/*

# Record initial files and save default config files
RUN mkdir -p /opt/tchmi-defaults \
    && cd /etc/TwinCAT/Functions/TF2000-HMI-Server \
    && find . -maxdepth 1 -mindepth 1 | sed 's|^\./||' > /opt/tchmi-defaults/base_items.list \
    && find . -type f -iname "*.config.json" -exec cp --parents {} /opt/tchmi-defaults/ \;

EXPOSE 2020/TCP
EXPOSE 2010/TCP

WORKDIR /app
COPY ./tc31-hmi-base/entrypoint.sh /app/

CMD [ "/bin/sh", "/app/entrypoint.sh"]