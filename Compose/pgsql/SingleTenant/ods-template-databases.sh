#!/bin/sh
#-- SPDX-License-Identifier: Apache-2.0
#-- Licensed to the Ed-Fi Alliance under one or more agreements.
#-- The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
#-- See the LICENSE and NOTICES files in the project root for more information.

# Creates the Ods_Minimal_Template and Ods_Populated_Template databases that Admin API's
# Instance Management feature (AppSettings__EnableDataStoreManagement) clones from when
# creating new ODS databases (CREATE DATABASE ... TEMPLATE Ods_Minimal_Template/Ods_Populated_Template).
# Mounted into every db-ods* container of this compose file. Runs only on the container's first
# start (empty data volume), like any other /docker-entrypoint-initdb.d script.
#
# IMPORTANT: this script must be mounted under a name that sorts AFTER the image's own
# init-database.sh (e.g. z-ods-template-databases.sh). init-database.sh creates the "postgres"
# role when POSTGRES_USER is not "postgres", and the template SQL dumps assign object ownership
# to that role, so restoring them before it exists fails and leaves db-ods without EdFi_Ods.
#
# Ods_Minimal_Template: restored from MINIMAL_SQL_PATH when that file is mounted (see the
#   SQL_BACKUPS_FOLDER* examples in the compose-*-env.override.yml.example file); otherwise from
#   the minimal template SQL bundled in the edfialliance/ods-api-db-ods-minimal image, which
#   always matches the ODS / API version (TAG) in use.
# Ods_Populated_Template: restored only when POPULATED_SQL_PATH is mounted; skipped otherwise.

set -e
set +x

MINIMAL_SQL_PATH="${MINIMAL_SQL_PATH:-/var/opt/pgsql/data/sql-backups/EdFi.Ods.Minimal.Template.sql}"
POPULATED_SQL_PATH="${POPULATED_SQL_PATH:-/var/opt/pgsql/data/sql-backups/EdFi.Ods.Populated.Template.sql}"

if [ ! -f "$MINIMAL_SQL_PATH" ]; then
    # Same selection as the image's own init-database.sh.
    if [ "$TPDM_ENABLED" = true ] && [ -f /tmp/EdFi_Ods_Minimal_Template_TPDM_Core.sql ]; then
        MINIMAL_SQL_PATH=/tmp/EdFi_Ods_Minimal_Template_TPDM_Core.sql
    elif [ -f /tmp/EdFi_Ods_Minimal_Template.sql ]; then
        MINIMAL_SQL_PATH=/tmp/EdFi_Ods_Minimal_Template.sql
    fi
fi

create_template_database() {
    db_name="$1"
    sql_path="$2"

    if [ ! -f "$sql_path" ]; then
        echo "WARNING: '$sql_path' not found - skipping $db_name setup."
        return 0
    fi

    echo "Creating and restoring $db_name from $sql_path..."
    psql --username "$POSTGRES_USER" --dbname postgres -v ON_ERROR_STOP=1 \
        -c "CREATE DATABASE \"$db_name\";"
    psql --username "$POSTGRES_USER" --dbname "$db_name" -v ON_ERROR_STOP=1 \
        -f "$sql_path" > /dev/null
    psql --username "$POSTGRES_USER" --dbname postgres -v ON_ERROR_STOP=1 \
        -c "UPDATE pg_database SET datistemplate = true WHERE datname = '$db_name';"
}

create_template_database "Ods_Minimal_Template" "$MINIMAL_SQL_PATH"
create_template_database "Ods_Populated_Template" "$POPULATED_SQL_PATH"
