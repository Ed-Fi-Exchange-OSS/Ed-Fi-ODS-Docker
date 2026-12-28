#!/bin/bash
# SPDX-License-Identifier: Apache-2.0
# Licensed to the Ed-Fi Alliance under one or more agreements.
# The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
# See the LICENSE and NOTICES files in the project root for more information.

# Imports the "edfi" realm used by Admin App, starts Keycloak, and creates the
# Admin App administrator user and the client used by sandbox-init.js if they
# don't exist yet. The administrator's password is set again on every start.
set -e

KCADM="/opt/keycloak/bin/kcadm.sh"
KCADM_CONFIG="--config /tmp/kcadm.config"

# The health check looks for this file, which stays when the container restarts.
rm -f /tmp/ready

sed -e "s|{{BASE_URL}}|${BASE_URL}|g" \
    -e "s|{{BASE_URL_DEV}}|http://localhost:3333|g" \
    -e "s|{{KEYCLOAK_EDFIADMINAPP_CLIENT_SECRET}}|${KEYCLOAK_EDFIADMINAPP_CLIENT_SECRET}|g" \
    -e "s|{{KEYCLOAK_EDFIADMINAPP_DEV_CLIENT_SECRET}}|${KEYCLOAK_EDFIADMINAPP_CLIENT_SECRET}-dev|g" \
    /tmp/realm-config.tmpl > /tmp/realm-config.json

# Keeps the realm, and any users added to it, if it was imported before.
/opt/keycloak/bin/kc.sh import --file /tmp/realm-config.json --override false

/opt/keycloak/bin/kc.sh start-dev &
KEYCLOAK_PID=$!

# Reports the problem and stays up without /tmp/ready. The container then becomes unhealthy and
# "docker compose up" fails. If the script ended here, the container would restart forever instead.
fail() {
  echo "ERROR: $1" >&2
  wait $KEYCLOAK_PID
  exit 1
}

attempt=1
until LOGIN_ERROR=$($KCADM config credentials --server http://localhost:8080/auth --realm master \
    --user "$KC_BOOTSTRAP_ADMIN_USERNAME" --password "$KC_BOOTSTRAP_ADMIN_PASSWORD" $KCADM_CONFIG 2>&1); do
  if [[ "$LOGIN_ERROR" == *"Invalid user credentials"* ]]; then
    fail "Keycloak rejected KEYCLOAK_ADMIN_PASSWORD. Keycloak keeps the password from its first start, so set KEYCLOAK_ADMIN_PASSWORD to that value, or remove the vol-keycloak volume."
  fi
  if [ "$attempt" -eq 40 ]; then
    fail "Could not sign in to Keycloak with KEYCLOAK_ADMIN_PASSWORD: $LOGIN_ERROR"
  fi
  attempt=$((attempt + 1))
  sleep 5
done

if [ -z "$($KCADM get users -r edfi -q exact=true -q username="$ADMINAPP_ADMIN_USER" --fields id --format csv --noquotes $KCADM_CONFIG)" ]; then
  $KCADM create users -r edfi -s username="$ADMINAPP_ADMIN_USER" -s email="$ADMINAPP_ADMIN_USER" \
    -s emailVerified=true -s enabled=true -s firstName=Admin -s lastName=User $KCADM_CONFIG
fi
$KCADM set-password -r edfi --username "$ADMINAPP_ADMIN_USER" --new-password "$ADMINAPP_ADMIN_PASSWORD" $KCADM_CONFIG

if [ -z "$($KCADM get clients -r edfi -q clientId="$ADMINAPP_INIT_CLIENT_ID" --fields id --format csv --noquotes $KCADM_CONFIG)" ]; then
  SCOPE_ID=$($KCADM get client-scopes -r edfi --fields id,name --format csv --noquotes $KCADM_CONFIG | grep ',login:app$' | cut -d, -f1)
  if [ -z "$SCOPE_ID" ]; then
    SCOPE_ID=$($KCADM create client-scopes -r edfi -i -s name=login:app -s protocol=openid-connect \
      -s 'attributes."include.in.token.scope"=true' $KCADM_CONFIG)
  fi
  CLIENT_UUID=$($KCADM create clients -r edfi -i -s clientId="$ADMINAPP_INIT_CLIENT_ID" -s secret="$ADMINAPP_INIT_CLIENT_SECRET" \
    -s enabled=true -s serviceAccountsEnabled=true -s standardFlowEnabled=false -s directAccessGrantsEnabled=false $KCADM_CONFIG)
  $KCADM update "clients/$CLIENT_UUID/default-client-scopes/$SCOPE_ID" -r edfi $KCADM_CONFIG
  $KCADM create "clients/$CLIENT_UUID/protocol-mappers/models" -r edfi -s name=audience -s protocol=openid-connect \
    -s protocolMapper=oidc-audience-mapper -s 'config."included.custom.audience"=edfiadminapp-api' \
    -s 'config."access.token.claim"=true' $KCADM_CONFIG
fi

touch /tmp/ready
wait $KEYCLOAK_PID
