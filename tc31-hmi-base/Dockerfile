FROM debian:trixie-slim

# Install curl and ca-certificates to load bhf.asc signing file from beckhoff.com during build
RUN apt-get update \
    && apt-get install --yes --no-install-recommends \
    curl \
    ca-certificates

# Use login information in the bhf.conf file to authenticate against deb*.beckhoff.com
# See https://manpages.debian.org/testing/apt/apt_auth.conf.5.en.html for more information
RUN --mount=type=secret,id=apt \
    curl --fail --netrc-file "/run/secrets/apt" \
    -o /usr/share/keyrings/bhf.asc \
    https://deb.beckhoff.com/repo.pub

# Replace default debian.org package sources.
# From here on, all packages will be loaded from deb*.beckhoff.com
RUN rm /etc/apt/sources.list.d/debian.sources
COPY ./apt-config/bhf.list ./apt-config/debian.sources.list /etc/apt/sources.list.d/

# Install TwinCAT runtime package
ARG EXTRA_PACKAGES=""

# Install TwinCAT runtime and extra packages
RUN --mount=type=secret,id=apt \
    apt-get -o "Dir::Etc::netrc=/run/secrets/apt" update \
    && apt-get -o "Dir::Etc::netrc=/run/secrets/apt" install --yes --no-install-recommends \
       ${EXTRA_PACKAGES} \
    && rm -rf /var/lib/apt/lists/*

EXPOSE 2020/TCP
EXPOSE 2010/TCP

# Record initial files and save default config files
RUN mkdir -p /opt/tchmi-defaults \
    && cd /etc/TwinCAT/Functions/TF2000-HMI-Server \
    && find . -maxdepth 1 -mindepth 1 | sed 's|^\./||' > /opt/tchmi-defaults/base_items.list \
    && find . -type f -iname "*.config.json" -exec cp --parents {} /opt/tchmi-defaults/ \;

WORKDIR /app
COPY ./tc31-hmi-base/entrypoint.sh /app/

CMD [ "/bin/sh", "/app/entrypoint.sh"]
