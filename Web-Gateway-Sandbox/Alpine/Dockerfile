# SPDX-License-Identifier: Apache-2.0
# Licensed to the Ed-Fi Alliance under one or more agreements.
# The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
# See the LICENSE and NOTICES files in the project root for more information.

# Base image
FROM nginx/nginx-unprivileged:1.30.9-alpine3.24@sha256:4d4a6da0f8f556d28219a23cf9560936a6c340575989adb5446e56847bf74829
LABEL maintainer="Ed-Fi Alliance, LLC and Contributors <techsupport@ed-fi.org>"

ENV ODS_VIRTUAL_NAME=api
ENV ADMIN_API_VIRTUAL_NAME=adminapi
ENV SANDBOX_ADMIN_VIRTUAL_NAME=admin
ENV DOCS_VIRTUAL_NAME=docs

# The base image can lag behind Alpine security fixes, so upgrade the installed
# packages at build time.
USER root
RUN apk upgrade --no-cache
USER 101

COPY ./default.conf.template /etc/nginx/templates/

EXPOSE 443
