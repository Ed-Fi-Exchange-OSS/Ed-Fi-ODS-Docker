// SPDX-License-Identifier: Apache-2.0
// Licensed to the Ed-Fi Alliance under one or more agreements.
// The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
// See the LICENSE and NOTICES files in the project root for more information.

// Prepares a new sandbox environment, then exits:
//   1. Creates a Minimal and a Populated ODS instance with Admin API.
//   2. Creates an application for each one that uses the keys and secrets from .env.
//   3. Connects the environment in Admin App and gives it to a team that the
//      administrator belongs to.
// Every step checks for existing data first, so it is safe to run again.
// Runs in the Admin App API image, which has Node.js and the "pg" package.

const { randomBytes } = require('crypto');
const { Client } = require('/app/node_modules/pg');

const env = (name) => {
  if (!process.env[name]) throw new Error(`${name} is not set`);
  return process.env[name];
};

const ADMIN_API = env('ADMIN_API_URL');
const ADMIN_APP = env('ADMINAPP_API_URL');
const TEAM_NAME = 'Sandbox Team';
const VENDOR_NAME = 'Sandbox Vendor';
const ENVIRONMENT_NAME = 'Docker Sandbox';
const GRAND_BEND_ISD = 255901;

const SANDBOXES = [
  { name: 'Minimal Sandbox', template: 'Minimal', key: env('MINIMAL_KEY'), secret: env('MINIMAL_SECRET') },
  // Admin API calls the populated template "Sample".
  { name: 'Populated Sandbox', template: 'Sample', key: env('POPULATED_KEY'), secret: env('POPULATED_SECRET') },
];

const sleep = (seconds) => new Promise((resolve) => setTimeout(resolve, seconds * 1000));

async function request(method, url, { token, json, form } = {}) {
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  if (json) headers['Content-Type'] = 'application/json';
  const body = json ? JSON.stringify(json) : form ? new URLSearchParams(form) : undefined;
  const response = await fetch(url, { method, headers, body });
  const text = await response.text();
  if (!response.ok) throw new Error(`${method} ${url} returned ${response.status}: ${text.slice(0, 300)}`);
  return text.startsWith('{') || text.startsWith('[') ? JSON.parse(text) : text;
}

async function connect(host, database) {
  const client = new Client({
    host,
    port: 5432,
    database,
    user: env('POSTGRES_USER'),
    password: env('POSTGRES_PASSWORD'),
  });
  await client.connect();
  return client;
}

async function waitUntilReachable(url) {
  for (let attempt = 1; ; attempt++) {
    try {
      return await request('GET', url);
    } catch (error) {
      if (attempt === 60) throw error;
      await sleep(5);
    }
  }
}

async function createSandboxes(adminDb) {
  const { rows } = await adminDb.query('SELECT key FROM dbo.apiclients WHERE key = ANY($1)', [
    SANDBOXES.map((s) => s.key),
  ]);
  const missing = SANDBOXES.filter((s) => !rows.some((r) => r.key === s.key));
  if (missing.length === 0) {
    console.log('The sandbox keys already exist.');
    return;
  }

  const clientId = `sandbox-init-${randomBytes(4).toString('hex')}`;
  const clientSecret = `${randomBytes(24).toString('base64url')}aA1!`;
  await request('POST', `${ADMIN_API}/connect/register`, {
    form: { ClientId: clientId, ClientSecret: clientSecret, DisplayName: 'Sandbox setup' },
  });
  const { access_token: token } = await request('POST', `${ADMIN_API}/connect/token`, {
    form: {
      client_id: clientId,
      client_secret: clientSecret,
      grant_type: 'client_credentials',
      scope: 'edfi_admin_api/full_access',
    },
  });
  const list = (resource) => request('GET', `${ADMIN_API}/v2/${resource}?offset=0&limit=500`, { token });

  const existing = await list('odsInstances');
  for (const sandbox of missing.filter((s) => !existing.some((i) => i.name === s.name))) {
    console.log(`Creating the ODS instance "${sandbox.name}"...`);
    await request('POST', `${ADMIN_API}/v2/odsInstances/manage`, {
      token,
      json: { name: sandbox.name, databaseTemplate: sandbox.template },
    });
  }

  let instances;
  for (let attempt = 1; ; attempt++) {
    instances = await list('odsInstances');
    if (missing.every((s) => instances.some((i) => i.name === s.name))) break;
    if (attempt === 60) throw new Error('Timed out waiting for Admin API to create the ODS instances');
    await sleep(5);
  }

  const findVendor = async () => (await list('vendors')).find((v) => v.company === VENDOR_NAME);
  if (!(await findVendor())) {
    await request('POST', `${ADMIN_API}/v2/vendors`, {
      token,
      json: {
        company: VENDOR_NAME,
        namespacePrefixes: 'uri://ed-fi.org,uri://gbisd.edu,uri://tpdm.ed-fi.org',
        contactName: 'Sandbox',
        contactEmailAddress: 'sandbox@example.com',
      },
    });
  }
  const vendor = await findVendor();

  for (const sandbox of missing) {
    const application = await request('POST', `${ADMIN_API}/v2/applications`, {
      token,
      json: {
        applicationName: `${sandbox.name} Application`,
        vendorId: vendor.id,
        claimSetName: 'Ed-Fi Sandbox',
        educationOrganizationIds: [GRAND_BEND_ISD],
        odsInstanceIds: [instances.find((i) => i.name === sandbox.name).id],
      },
    });
    // Admin API always generates the credentials, so replace them with the ones from .env.
    await adminDb.query('UPDATE dbo.apiclients SET key = $1, secret = $2, secretishashed = false WHERE key = $3', [
      sandbox.key,
      sandbox.secret,
      application.key,
    ]);
    console.log(`Created the application for "${sandbox.name}".`);
  }
}

async function connectAdminApp(appDb) {
  const machineClient = env('ADMINAPP_INIT_CLIENT_ID');
  const findId = async (table, column, value) =>
    (await appDb.query(`SELECT id FROM "${table}" WHERE "${column}" = $1`, [value])).rows[0]?.id;

  // The Keycloak client needs a matching Admin App user. It is only active while this script runs.
  await appDb.query(
    `INSERT INTO "user" ("username", "clientId", "description", "roleId", "isActive", "userType")
     VALUES ($1, $2, 'Sandbox setup', $3, true, 'machine')
     ON CONFLICT ("username") DO UPDATE SET "isActive" = true`,
    [machineClient, machineClient, await findId('role', 'name', 'Global admin')]
  );

  try {
    const { access_token: token } = await request('POST', env('OIDC_TOKEN_URL'), {
      form: {
        grant_type: 'client_credentials',
        client_id: machineClient,
        client_secret: env('ADMINAPP_INIT_CLIENT_SECRET'),
      },
    });
    const post = (resource, json) => request('POST', `${ADMIN_APP}/api/${resource}`, { token, json });

    if (!(await findId('sb_environment', 'name', ENVIRONMENT_NAME))) {
      console.log('Connecting the environment in Admin App...');
      await post('sb-environments', {
        name: ENVIRONMENT_NAME,
        version: 'v2',
        odsApiDiscoveryUrl: env('ODS_API_URL'),
        adminApiUrl: ADMIN_API,
        environmentLabel: 'sandbox',
        isMultitenant: false,
        startingBlocks: false,
      });
    }
    const environmentId = await findId('sb_environment', 'name', ENVIRONMENT_NAME);

    let tenantId;
    for (let attempt = 1; !(tenantId = await findId('edfi_tenant', 'sbEnvironmentId', environmentId)); attempt++) {
      if (attempt === 24) throw new Error('Timed out waiting for Admin App to sync the tenant');
      await sleep(5);
    }

    if (!(await findId('team', 'name', TEAM_NAME))) await post('teams', { name: TEAM_NAME });
    const teamId = await findId('team', 'name', TEAM_NAME);

    if (!(await findId('user_team_membership', 'teamId', teamId))) {
      await post('user-team-memberships', {
        teamId,
        userId: await findId('user', 'username', env('ADMINAPP_ADMIN_USER')),
        roleId: await findId('role', 'name', 'Tenant admin'),
      });
    }
    if (!(await findId('ownership', 'teamId', teamId))) {
      await post('ownerships', {
        type: 'edfiTenant',
        teamId,
        edfiTenantId: tenantId,
        roleId: await findId('role', 'name', 'Full ownership'),
      });
    }
    console.log(`"${TEAM_NAME}" owns the environment "${ENVIRONMENT_NAME}".`);
  } finally {
    await appDb.query('UPDATE "user" SET "isActive" = false WHERE "username" = $1', [machineClient]);
  }
}

async function main() {
  await waitUntilReachable(ADMIN_API);
  await waitUntilReachable(env('ODS_API_URL'));
  await waitUntilReachable(`${ADMIN_APP}/api/healthcheck`);
  await waitUntilReachable(env('OIDC_TOKEN_URL').replace('/protocol/openid-connect/token', ''));

  const adminDb = await connect('db-admin', 'EdFi_Admin');
  const appDb = await connect('db-adminapp', 'sbaa');
  try {
    // The instances go first, so that Admin App finds them when it syncs the environment.
    await createSandboxes(adminDb);
    await connectAdminApp(appDb);
  } finally {
    await adminDb.end();
    await appDb.end();
  }
  console.log('The sandbox environment is ready.');
}

main().catch((error) => {
  console.error(error.message, error.cause?.message ?? '');
  process.exit(1);
});
