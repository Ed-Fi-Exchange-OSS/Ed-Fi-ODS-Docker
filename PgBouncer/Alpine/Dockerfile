# SPDX-License-Identifier: Apache-2.0
# Licensed to the Ed-Fi Alliance under one or more agreements.
# The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
# See the LICENSE and NOTICES files in the project root for more information.

FROM alpine:3.25.1@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e

# Packages are not version-pinned: each Alpine release branch carries a single
# version of each package, so the alpine tag above already fixes the package set.
# Explicit pins would break the build whenever Dependabot bumps the base image
# to a release with newer bash or pgbouncer, and no CI job builds this image.
# hadolint ignore=DL3018
RUN apk add --no-cache bash pgbouncer && \
    adduser -D -H -s /sbin/nologin pgbouncer && \
    mkdir -p /etc/pgbouncer /var/log/pgbouncer && \
    chown -R pgbouncer:pgbouncer /etc/pgbouncer /var/log/pgbouncer

COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

USER pgbouncer
WORKDIR /etc/pgbouncer

EXPOSE 6432

# PgBouncer configuration environment variables.
# PGBOUNCER_SET_DATABASE_PASSWORD is a yes/no flag, not a secret, and is part of
# the public interface used by the compose files, so it is not renamed.
# hadolint ignore=DL3064
ENV PGBOUNCER_PORT=6432 \
  PGBOUNCER_DATABASE="*" \
  PGBOUNCER_EXTRA_FLAGS="" \
  POSTGRESQL_PORT=5432 \
  POSTGRESQL_HOST=postgres \
  PGBOUNCER_SET_DATABASE_USER="yes" \
  PGBOUNCER_SET_DATABASE_PASSWORD="yes"

# Health check: ensure PgBouncer is listening on port 6432
HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
  CMD ["bash", "-c", "timeout 1 bash -c '</dev/tcp/localhost/6432' && echo OK || exit 1"]

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["pgbouncer", "/etc/pgbouncer/pgbouncer.ini"]
