# PgSql SingleTenant with ODS Context Configuration Example
This configuration shows a basic example of explicit data segmentation strategy based on school year, i.e., the school year becomes a required part of the API route segments.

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
  feature. This topology runs a separate ODS database (and PgBouncer) per school year
  (`pb_ods_2022`, `pb_ods_2023`), but `ConnectionStrings__EdFi_Ods`/`EdFi_Master` is a single
  pair, so it points at `pb_ods_2023` (the latest year). New databases created through the API
  land on that host only. A static compose file can't start a new per-year host.
* New databases are cloned from Postgres template databases that `ods-template-databases.sh`
  builds on each `db-ods-YYYY`'s first startup. `Ods_Minimal_Template` is always built, from the
  minimal template SQL bundled in the `ods-api-db-ods-minimal` image unless you mount your own.
  `Ods_Populated_Template` is only built if you mount a populated template SQL dump (see the
  `SQL_BACKUPS_FOLDER_<year>` examples in
  `compose-single-tenant-odscontext-env.override.yml.example`; `db-ods-2023` is the one Instance
  Management uses).
* `PREVENT_DUPLICATE_APPLICATIONS` (default: `false`) rejects registering an application that
  duplicates an existing one. It only applies to `ADMINAPI_MODE=V2`: V3 always rejects duplicate
  vendors, applications and API clients.
* Swagger UI is enabled by default (`SwaggerSettings__EnableSwagger: "true"`).
* `AUDIT_LOGGING_ENABLED` (default: `true`) turns Admin API's audit logging on or off.
* Admin API trusts the nginx gateway's `X-Forwarded-*` headers
  (`REVERSE_PROXY_USE_FORWARDED_HEADERS`, default `true`; `REVERSE_PROXY_KNOWN_NETWORKS`, default
  `172.16.0.0/12,192.168.0.0/16`), so it sees the real client IP and the public `https` URL.
