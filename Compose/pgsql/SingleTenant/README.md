# PgSql SingleTenant Configuration Example
This configuration shows a basic example of a single tenant configuration where a single ODS database serves all data going through the API. While this example has one ODS for demonstration purposes, single tenant deployments can support separate ODS databases per school year and district.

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
  feature, which lets Admin API create and delete ODS databases on `db-ods` (through `pb-ods`,
  using the `ConnectionStrings__EdFi_Ods`/`EdFi_Master` settings this compose file sets).
* New databases are cloned from Postgres template databases that `ods-template-databases.sh`
  builds on `db-ods`'s first startup. `Ods_Minimal_Template` is always built, from the minimal
  template SQL bundled in the `ods-api-db-ods-minimal` image unless you mount your own.
  `Ods_Populated_Template` is only built if you mount a populated template SQL dump (see
  `SQL_BACKUPS_FOLDER` in `.env.example` and `compose-single-tenant-env.override.yml.example`).
* `PREVENT_DUPLICATE_APPLICATIONS` (default: `false`) rejects registering an application that
  duplicates an existing one. It only applies to `ADMINAPI_MODE=V2`: V3 always rejects duplicate
  vendors, applications and API clients.
* Swagger UI is enabled by default (`SwaggerSettings__EnableSwagger: "true"`).
* `AUDIT_LOGGING_ENABLED` (default: `true`) turns Admin API's audit logging on or off.
* Admin API trusts the nginx gateway's `X-Forwarded-*` headers
  (`REVERSE_PROXY_USE_FORWARDED_HEADERS`, default `true`; `REVERSE_PROXY_KNOWN_NETWORKS`, default
  `172.16.0.0/12,192.168.0.0/16`), so it sees the real client IP and the public `https` URL.
