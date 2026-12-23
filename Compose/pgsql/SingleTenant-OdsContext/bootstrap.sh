#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Licensed to the Ed-Fi Alliance under one or more agreements.
# The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
# See the LICENSE and NOTICES files in the project root for more information.

set -e
set +x

if [[ -z "$POSTGRES_PORT" ]]; then
  export POSTGRES_PORT=5432
fi

# Encrypts a connection string the way Admin API and the ODS / API store it in
# dbo.OdsInstances: base64(IV)|base64(AES-256-CBC ciphertext)|base64(HMAC-SHA256 of the
# ciphertext), keyed by ODS_CONNECTION_STRING_ENCRYPTION_KEY (a base64 256-bit key). Admin API
# must be able to decrypt these rows (e.g. to refresh each instance's education organizations).
# If no key is set, the connection string is returned unencrypted, as before.
encrypt_connection_string() {
  if [ -z "$ODS_CONNECTION_STRING_ENCRYPTION_KEY" ]; then
    printf '%s' "$1"
    return 0
  fi

  encrypted_connection_string=$(psql --username "$POSTGRES_USER" --port $POSTGRES_PORT --dbname "EdFi_Admin" \
    -q -At -v ON_ERROR_STOP=1 -v conn="$1" -v key="$ODS_CONNECTION_STRING_ENCRYPTION_KEY" <<'EOSQL'
CREATE EXTENSION IF NOT EXISTS pgcrypto;
WITH k AS (SELECT decode(:'key', 'base64') AS key, gen_random_bytes(16) AS iv),
     c AS (SELECT key, iv, encrypt_iv(convert_to(:'conn', 'UTF8'), key, iv, 'aes-cbc/pad:pkcs') AS ct FROM k)
SELECT translate(encode(iv, 'base64') || '|' || encode(ct, 'base64') || '|' || encode(hmac(ct, key, 'sha256'), 'base64'), E'\n', '')
FROM c
WHERE length(key) = 32;
EOSQL
)

  if [ -z "$encrypted_connection_string" ]; then
    echo "ERROR: ODS_CONNECTION_STRING_ENCRYPTION_KEY must be a base64-encoded 256-bit (32-byte) key." >&2
    return 1
  fi

  printf '%s' "$encrypted_connection_string"
}

ODS_INSTANCE_CONNECTION_STRING=$(encrypt_connection_string "host=pb_ods_2022;port=${ODS_PGBOUNCER_PORT};username=${POSTGRES_USER};password=${POSTGRES_PASSWORD};database=EdFi_Ods;pooling=${NPG_POOLING_ENABLED};minimum pool size=10;maximum pool size=${NPG_API_MAX_POOL_SIZE_ODS};Application Name=EdFi.Ods.WebApi")

echo "Setting up 2022 ODS Instance..."
psql --username "$POSTGRES_USER" --port $POSTGRES_PORT --dbname "EdFi_Admin" <<-EOSQL

\set ods_instance_name '2022'
\set ods_instance_type 'ODS'
\set context_key '${CONTEXT_KEY}'
\set context_value '2022'
\set ods_instance_connection_string '${ODS_INSTANCE_CONNECTION_STRING}'

INSERT INTO dbo.OdsInstances (Name, InstanceType, ConnectionString)
SELECT :'ods_instance_name', :'ods_instance_type', :'ods_instance_connection_string'
WHERE NOT EXISTS (SELECT 1 FROM dbo.OdsInstances WHERE Name = :'ods_instance_name' AND InstanceType = :'ods_instance_type');

SELECT LASTVAL() AS ods_instance_id;
\gset

INSERT INTO dbo.OdsInstanceContexts (OdsInstance_OdsInstanceId, ContextKey, ContextValue)
SELECT :ods_instance_id, :'context_key', :'context_value'
WHERE NOT EXISTS (SELECT 1 FROM dbo.OdsInstanceContexts WHERE OdsInstance_OdsInstanceId = :ods_instance_id AND ContextKey = :'context_key' AND ContextValue = :'context_value');

EOSQL


ODS_INSTANCE_CONNECTION_STRING=$(encrypt_connection_string "host=pb_ods_2023;port=${ODS_PGBOUNCER_PORT};username=${POSTGRES_USER};password=${POSTGRES_PASSWORD};database=EdFi_Ods;pooling=${NPG_POOLING_ENABLED};minimum pool size=10;maximum pool size=${NPG_API_MAX_POOL_SIZE_ODS};Application Name=EdFi.Ods.WebApi")

echo "Setting up 2023 ODS Instance..."
psql --username "$POSTGRES_USER" --port $POSTGRES_PORT --dbname "EdFi_Admin" <<-EOSQL

\set ods_instance_name '2023'
\set ods_instance_type 'ODS'
\set context_key '${CONTEXT_KEY}'
\set context_value '2023'
\set ods_instance_connection_string '${ODS_INSTANCE_CONNECTION_STRING}'

INSERT INTO dbo.OdsInstances (Name, InstanceType, ConnectionString)
SELECT :'ods_instance_name', :'ods_instance_type', :'ods_instance_connection_string'
WHERE NOT EXISTS (SELECT 1 FROM dbo.OdsInstances WHERE Name = :'ods_instance_name' AND InstanceType = :'ods_instance_type');

SELECT LASTVAL() AS ods_instance_id;
\gset

INSERT INTO dbo.OdsInstanceContexts (OdsInstance_OdsInstanceId, ContextKey, ContextValue)
SELECT :ods_instance_id, :'context_key', :'context_value'
WHERE NOT EXISTS (SELECT 1 FROM dbo.OdsInstanceContexts WHERE OdsInstance_OdsInstanceId = :ods_instance_id AND ContextKey = :'context_key' AND ContextValue = :'context_value');

EOSQL


