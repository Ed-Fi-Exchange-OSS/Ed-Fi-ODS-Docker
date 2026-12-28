# Ed-Fi Web Gateway Sandbox
Provides docker deployment for nginx as a proxy for the Ed-Fi ODS/API, along with the SwaggerUI, Admin API, Admin App, Keycloak, and Sandbox Admin. The ODS/API and the SwaggerUI are required. The others are optional: the gateway returns 502 for the path of a service that is not in the environment.

## Image Variants
The only supported image at this time is an Alpine-based implementation using [nginx/nginx-unprivileged](https://hub.docker.com/r/nginx/nginx-unprivileged).

`edfialliance/ods-api-web-gateway-sandbox:<version>`

## Supported Environment Variables
```
ODS_VIRTUAL_NAME=<virtual name for the ods endpoint>
ADMIN_API_VIRTUAL_NAME=<virtual name for the Admin API endpoint>
SANDBOX_ADMIN_VIRTUAL_NAME=<virtual name for the sandbox admin endpoint>
DOCS_VIRTUAL_NAME=<virtual name for the swagger ui endpoint>
```

## License Information
View [license information](https://github.com/Ed-Fi-Alliance-OSS/Ed-Fi-ODS-Docker/blob/main/LICENSE) for the software contained in this image.

As with all Docker images, these likely also contain other software which may be under other licenses (such as Bash, etc. from the base distribution, along with any direct or indirect dependencies of the primary software being contained).

As for any pre-built image usage, it is the image user's responsibility to ensure that any use of this image complies with any relevant licenses for all software contained within.
