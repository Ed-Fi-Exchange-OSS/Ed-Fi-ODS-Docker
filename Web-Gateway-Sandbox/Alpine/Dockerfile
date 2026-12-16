# SPDX-License-Identifier: Apache-2.0
# Licensed to the Ed-Fi Alliance under one or more agreements.
# The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
# See the LICENSE and NOTICES files in the project root for more information.

# Base image
FROM nginxinc/nginx-unprivileged:1.27.3-alpine3.20@sha256:9e7238f579a54582263a960d1b0094b4a3ecce641342eda3f8e2ff82b1703d2b
LABEL maintainer="Ed-Fi Alliance, LLC and Contributors <techsupport@ed-fi.org>"

ENV ODS_VIRTUAL_NAME=api
ENV SANDBOX_ADMIN_VIRTUAL_NAME=admin
ENV DOCS_VIRTUAL_NAME=docs

COPY ./default.conf.template /etc/nginx/templates/

EXPOSE 443
