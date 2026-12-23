# PgSql MultiTenant with ODS Context Configuration Example
This configuration shows a basic example of a multi tenant configuration with an explicit data segmentation strategy based on the school year. Deployment has one Admin, Security per tenant, and one ODS per school year. ODS for the school year is selected based on the school year in the API route segment.

Includes the following web applications:
* Ed-Fi Web API
* Ed-FI ODS Admin Api

See [Ed-Fi Docker Compose Architecture](https://docs.ed-fi.org/reference/docker/ed-fi-docker-compose-architecture) for more information.

## Admin API Settings

* `ADMINAPI_MODE` (default: `V3`) selects the Admin API mode. V3 is not backwards compatible
  with V2 clients: ODS instances are called "data stores", claim set payloads are simpler and
  errors use Problem Details. Set `ADMINAPI_MODE=V2` to keep the previous behavior.
* `ODS_CONNECTION_STRING_ENCRYPTION_KEY` is shared by the ODS / API, Admin API
  (`AppSettings__EncryptionKey`) and db-admin's `bootstrap.sh`, which encrypts the
  `OdsInstances` connection strings it seeds. Admin API and the ODS / API must use the same key,
  because each one reads connection strings the other wrote. It must be a base64-encoded
  256-bit key (for example `openssl rand -base64 32`). `bootstrap.sh` only runs on db-admin's
  first startup, so remove the db-admin volume(s) of an existing environment to re-seed
  encrypted connection strings.
* `ENABLE_DATA_STORE_MANAGEMENT` (default: `false`) enables Admin API's Instance Management
  feature. This topology runs a separate ODS database (and PgBouncer) per school year per
  tenant, but `Tenants__<tenant>__ConnectionStrings__EdFi_Ods`/`EdFi_Master` is a single pair
  per tenant, so each tenant points at its `pb-ods-tenantN-2023` host (the latest year). New
  databases created through the API land on that host only. A static compose file can't start
  a new per-year host.
* New databases are cloned from Postgres template databases that `ods-template-databases.sh`
  builds on each `db-ods-tenantN-YYYY`'s first startup. `Ods_Minimal_Template` is always built,
  from the minimal template SQL bundled in the `ods-api-db-ods-minimal` image unless you mount
  your own. `Ods_Populated_Template` is only built if you mount a populated template SQL dump (see
  the `SQL_BACKUPS_FOLDER_TENANT<n>_<year>` examples in
  `compose-multi-tenant-odscontext-env.override.yml.example`; `db-ods-tenant1-2023` and
  `db-ods-tenant2-2023` are the ones Instance Management uses).
* `PREVENT_DUPLICATE_APPLICATIONS` (default: `false`) rejects registering an application that
  duplicates an existing one. It only applies to `ADMINAPI_MODE=V2`: V3 always rejects duplicate
  vendors, applications and API clients.
* Swagger UI is enabled by default. Set `SWAGGER_DEFAULT_TENANT` (default: `tenant1`), because
  Swagger UI doesn't send a tenant identifier on its own when multi-tenancy is enabled.
* `AUDIT_LOGGING_ENABLED` (default: `true`) turns Admin API's audit logging on or off.
* Admin API trusts the nginx gateway's `X-Forwarded-*` headers
  (`REVERSE_PROXY_USE_FORWARDED_HEADERS`, default `true`; `REVERSE_PROXY_KNOWN_NETWORKS`, default
  `172.16.0.0/12,192.168.0.0/16`), so it sees the real client IP and the public `https` URL.
