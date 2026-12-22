#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Licensed to the Ed-Fi Alliance under one or more agreements.
# The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
# See the LICENSE and NOTICES files in the project root for more information.

# Admin API creates new ODS instances by copying the Ods_Minimal_Template and
# Ods_Populated_Template databases. The sandbox database image names them
# EdFi_Ods_Minimal_Template and EdFi_Ods_Populated_Template, so copy them to the
# names Admin API expects. Runs once, on the first start with an empty volume.
set -e

for template in Minimal Populated; do
  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
    CREATE DATABASE "Ods_${template}_Template" TEMPLATE "EdFi_Ods_${template}_Template";
    ALTER DATABASE "Ods_${template}_Template" WITH IS_TEMPLATE true;
EOSQL
done

# The image stops PostgreSQL after this script, and fails if that takes longer than
# 60 seconds. Write the new data to disk now, so that it stops quickly.
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -c "CHECKPOINT;"
