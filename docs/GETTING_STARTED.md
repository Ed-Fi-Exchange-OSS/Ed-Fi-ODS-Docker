# Getting Started with Docker Containers for Ed-Fi ODS

This guide provides basic instructions for creating and tearing down Docker containers for the Ed-Fi ODS API sandbox installation using the files in this repository. For more detailed information, please refer to the [Docker Deployment document](https://docs.ed-fi.org/reference/docker/) in Tech Docs.

## Prerequisites

Before you begin, make sure you have the following installed:

- **Docker Desktop**: [Install Docker](https://docs.docker.com/get-docker/).
- **PowerShell**: Required to run certain scripts.
- **Bash shell environment**: Required to run the script to generate a self-signed SSL certificate.

## Setting Up the Environment

### Step 1: Clone or Extract the Repository

If you still need to do so, clone the repository or extract its contents.

```
git clone https://github.com/Ed-Fi-Alliance-OSS/Ed-Fi-ODS-Docker.git
cd Ed-Fi-ODS-Docker
```

### Step 2: Generate the encryption keys

The ODS database connection strings are stored in the EdFi_Admin database and encrypted at rest. To support encryption and decryption, a Base64-encoded 256-bit encryption key must be provided via an environmental variable in the next step. To generate a new random encryption key, run the following commands in PowerShell.
```PowerShell
$aes = [System.Security.Cryptography.Aes]::Create()
$aes.KeySize = 256
$aes.GenerateKey()
[System.Convert]::ToBase64String($aes.Key)
```

Admin App encrypts the credentials it stores with a different key, made of 64 hexadecimal characters. To generate it, run this command in Bash:

```sh
openssl rand -hex 32
```


### Step 3: Set Up Environment Variables File

Create a file named `.env` in the root folder with the contents below. **Replace '<base64-encoded 256-bit key>' and '<64 hexadecimal characters>' with the keys generated in Step 2, and replace each '<random string>' and '<password>' with a value of your own.** Also, ensure the `LOGS_FOLDER` value is a folder on the host system that the Docker engine has permission to wright to

```
LOGS_FOLDER=c:/tmp/logs
MINIMAL_KEY=minimal
MINIMAL_SECRET=minimalSecret
POPULATED_KEY=populated
POPULATED_SECRET=populatedSecret
POSTGRES_USER=postgres
POSTGRES_PASSWORD=P@ssw0rd
PGBOUNCER_LISTEN_PORT=6432
ODS_VIRTUAL_NAME=api
ADMIN_API_VIRTUAL_NAME=adminapi
TPDM_ENABLED=true
ODS_CONNECTION_STRING_ENCRYPTION_KEY=<base64-encoded 256-bit key>
SIGNING_KEY=<base64-encoded 256-bit key>

ADMINAPP_ADMIN_USER=admin@example.com
ADMINAPP_ADMIN_PASSWORD=<password>
ADMINAPP_DB_ENCRYPTION_KEY=<64 hexadecimal characters>
ADMINAPP_SESSION_SECRET=<random string>
KEYCLOAK_ADMIN_PASSWORD=<password>
KEYCLOAK_ADMINAPP_CLIENT_SECRET=<random string>

TAG=7.3.2
ADMINAPI_TAG=v2.4.0
ADMINAPI_DB_TAG=v2.4.0
ADMINAPP_TAG=v4.1.0
KEYCLOAK_TAG=26.1


# Specify a health check URL for ODS API, Admin API, and Swagger.
# RECOMMENDED: To use the default internal health check endpoints, set:
API_HEALTHCHECK_TEST="wget -q -O /dev/null http://localhost/health"
ADMIN_API_HEALTHCHECK_TEST="wget -q -O /dev/null http://adminapi/health"
SWAGGER_HEALTHCHECK_TEST="wget -q -O /dev/null http://localhost/health"
```

*For detailed information on configuring environment variables, please refer to the [Docker Deployment document](https://docs.ed-fi.org/reference/docker/) in Tech Docs.*


### Step 4: Generate an SSL certificate

The deployment requires a valid SSL certificate. Run the included `generate-cert.sh` script to create a self-signed SSL certificate. (On a Windows host, you must use Git Bash or WSL). The certificate generation process may take a few minutes to complete.
```sh
./generate-cert.sh
```

If you generated a certificate with an earlier version of this script, generate it again. Admin App needs a certificate that includes `localhost` as a subject alternative name.

### Step 5: Customize the Docker compose configuration (optional)

Under the ' Compose/pgsql ' folder, you will find a `compose-sandbox-env.yml` file. The `sandbox-env-up.ps1` PowerShell helper script uses this file to set up the required services.

A corresponding `compose-sandbox-env.override.yml.example` file is in the same folder. If additional customization is needed, rename this file as `compose-sandbox-env.override.yml` and edit it to include any settings you wish to change, such as port numbers or volume mappings. The PowerShell helper script will automatically apply values defined in the `compose-sandbox-env.override.yml` file when calling Docker Compose, overriding the default settings.

### Step 6: Launch the containers

Execute the `sandbox-env-up.ps1` helper script using PowerShell with administrative privileges:

```sh
./sandbox-env-up.ps1 -Engine PostgreSQL
```

### Step 7: Check Running Containers

Run the following command to verify that the necessary containers are up and running as expected, including services such as the Swagger UI and ODS API.

```sh
docker ps
```

### Step 8: Connect to the ODS Web Interfaces

Once the containers have started and finished initializing, the sandbox ODS web applications can be accessed using the following URLs (NOTE: these URLs may be different if settings were customized in the previous steps):

| Application | URL |
|:----------|:----------|
| Swagger UI | https://localhost |
| Admin App | https://localhost/adminapp/ |
| Admin API | https://localhost/adminapi |
| ODS API | https://localhost/api |


To sign in to Admin App, use the `ADMINAPP_ADMIN_USER` and `ADMINAPP_ADMIN_PASSWORD` values from your `.env` file.

On the first start, the `ed-fi-sandbox-init` container creates two sandboxes and then exits. This takes about five minutes, because the sample databases have to load first:

| Sandbox | Data | Key and secret |
|:----------|:----------|:----------|
| Minimal Sandbox | Descriptors only | `MINIMAL_KEY` and `MINIMAL_SECRET` |
| Populated Sandbox | Sample data for Grand Bend ISD | `POPULATED_KEY` and `POPULATED_SECRET` |

To create more sandboxes, select "Sandbox Team" in Admin App, then go to Docker Sandbox > default > ODSs and select Create. If the sandboxes are missing, check the output of `docker logs ed-fi-sandbox-init`.

### Step 9: Close the Admin API registration

The first start registers two Admin API clients: one to create the sandboxes and one for Admin App. Until you turn registration off, anyone who can reach port 443 can also register a client, with full access to Admin API.

When `docker logs ed-fi-sandbox-init` shows "The sandbox environment is ready.", add this line to your `.env` file and run `sandbox-env-up.ps1` again:

```
ADMIN_API_ALLOW_REGISTRATION=false
```

To connect another environment to this Admin API later, set it back to `true` while you do it.

### Step 10: Clean Up the Environment

Run the following PowerShell script to remove the Ed-Fi ODS Sandbox Docker containers and volumes.

```sh
./sandbox-env-clean.ps1
```

## Additional Information

- **Creating Custom Compose Files**:

In addition to the example compose files in the `Compose` folder,  the `Compose-Generator` folder in this repository contains a Docker file and a Mustache template for generating customized compose files. Instructions for using this tool can be found in the [Docker Deployment document](https://docs.ed-fi.org/reference/docker/) in Tech Docs.


## Troubleshooting

- **Upgrading from a sandbox with Sandbox Admin**: This environment uses new database volumes, `vol-sandbox-db-ods` and `vol-sandbox-db-admin`, and creates the sandboxes again. Your earlier data stays in `vol-db-ods` and `vol-db-admin`. The single-tenant environments use those names too, so check that you don't need them before you remove them.
- **Changed passwords and secrets**: `KEYCLOAK_ADMIN_PASSWORD`, `KEYCLOAK_ADMINAPP_CLIENT_SECRET` and `ADMINAPP_DB_ENCRYPTION_KEY` apply on the first start only. If Keycloak doesn't start, check the output of `docker logs ed-fi-keycloak`.
- **Keycloak administration**: The gateway doesn't expose the administration console. Use the `kcadm.sh` tool inside the `ed-fi-keycloak` container.
- **Port Conflicts**: If you encounter port conflicts, ensure no other services are running on the host machine which use port 443, or modify which port the web gateway uses by creating a `compose-sandbox-env.override.yml` file as described in Step 5.
