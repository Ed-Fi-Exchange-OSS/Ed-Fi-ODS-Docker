#!/bin/sh
#-- SPDX-License-Identifier: Apache-2.0
#-- Licensed to the Ed-Fi Alliance under one or more agreements.
#-- The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
#-- See the LICENSE and NOTICES files in the project root for more information.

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

EDFI_ODS_CONNECTION_STRING=$(encrypt_connection_string "host=$ODS_POSTGRES_HOST;port=$ODS_PGBOUNCER_PORT;username=$POSTGRES_USER;password=$POSTGRES_PASSWORD;database=EdFi_Ods;application name=EdFi.Ods.WebApi;pooling=${NPG_POOLING_ENABLED};minimum pool size=10;maximum pool size=${NPG_API_MAX_POOL_SIZE_ODS};")

echo "Setting up Multi Tenant for $TENANT_IDENTIFIER.."
psql --username "$POSTGRES_USER" --port $POSTGRES_PORT --dbname "EdFi_Admin" <<-EOSQL

UPDATE dbo.OdsInstances SET ConnectionString = '$EDFI_ODS_CONNECTION_STRING'
WHERE  EXISTS (SELECT 1 FROM dbo.OdsInstances WHERE Name = '$TENANT_IDENTIFIER ODS' AND InstanceType = 'ODS');

INSERT INTO dbo.OdsInstances (Name, InstanceType, ConnectionString)
SELECT '$TENANT_IDENTIFIER ODS', 'ODS', '$EDFI_ODS_CONNECTION_STRING'
WHERE NOT EXISTS (SELECT 1 FROM dbo.OdsInstances WHERE Name = '$TENANT_IDENTIFIER ODS' AND InstanceType = 'ODS');

EOSQL
