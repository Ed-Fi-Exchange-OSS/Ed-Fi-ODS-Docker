# ADR-001: The web gateway images stay on nginx-unprivileged instead of Docker Hardened Images

**Status:** Proposed \
**Date:** 2026-12-16 \
**Author:** Rafael Ceballos, with drafting assistance from Claude.

## Executive summary

The two web gateway images (`ods-api-web-gateway` and `ods-api-web-gateway-sandbox`) were built from
`nginxinc/nginx-unprivileged:1.27.3`. That image name stopped receiving updates when the project moved to
`nginx/nginx-unprivileged`, so the gateways missed the fix for CVE-2026-123007. Moving to
`nginx/nginx-unprivileged:1.30.9-alpine3.24` fixed the nginx CVE, but Trivy still reported three high
findings (CVE-2026-140044 in `busybox`, `busybox-binsh` and `ssl_client`, fixed in `1.37.0-r32`) from the
image's Alpine base. Docker Hardened Images (DHI) were evaluated as a replacement base for nginx and rejected.

The decision:

1. The gateways keep `nginx/nginx-unprivileged` as their base image, pinned by tag and digest.
2. Each gateway Dockerfile runs `apk upgrade --no-cache` at build time, so Alpine package fixes don't wait for
   an upstream nginx rebuild.
3. The gateways don't use `dhi.io/nginx`, for the reasons in [Alternatives considered](#alternatives-considered).
   [Known limitations](#known-limitations) lists what was not tried, as a starting point if this is
   re-evaluated.

## Context

### Scope

This decision covers the base image of the two NGINX web gateway images in `Web-Gateway/Alpine` and
`Web-Gateway-Sandbox/Alpine`. PgBouncer and Compose-Generator are built from `alpine` and `golang` and are not
part of it.

### Requirements

The PRD ([`docs/PRD-v3.md`](https://github.com/Ed-Fi-Exchange-OSS/Ed-Fi-ODS-Docker/pull/216)) constrains the
choice:

- **FR-IMG-1:** the gateways are NGINX-based images built on Alpine Linux.
- **FR-NET-4:** virtual path routing is configurable through environment variables (`ODS_VIRTUAL_NAME`,
  `SANDBOX_ADMIN_VIRTUAL_NAME`, `ADMIN_API_VIRTUAL_NAME`, `DOCS_VIRTUAL_NAME`).
- **NFR-COMPAT-1:** all container images are built on Alpine Linux.

### How the gateways apply their configuration

Each gateway Dockerfile copies `default.conf.template` to `/etc/nginx/templates/`. At container start, the
nginx image's entrypoint runs `/docker-entrypoint.d/20-envsubst-on-templates.sh`, which substitutes
`${ODS_VIRTUAL_NAME}`, `${ADMIN_API_VIRTUAL_NAME}` and `${SANDBOX_ADMIN_VIRTUAL_NAME}` and writes the result to
`/etc/nginx/conf.d/default.conf`. Without that step, nginx starts without the `/api`, `/adminapi` and `/admin`
locations. This is how FR-NET-4 is met today.

## Decision

### Keep nginx-unprivileged as the base image

`nginx/nginx-unprivileged` runs as user `101`, includes the entrypoint scripts that render the templates, and
is published for each stable nginx release. It meets FR-IMG-1, FR-NET-4 and NFR-COMPAT-1 without changing the
gateway configuration or the environment variables users already set.

### Upgrade Alpine packages at build time

The gateway Dockerfiles switch to `root`, run `apk upgrade --no-cache`, and switch back to user `101`. The
nginx-unprivileged image is rebuilt on its own schedule, and its Alpine packages can lag behind Alpine security
fixes. With the upgrade, the published gateway gets the fixes available when it is built. The images still run
as `101`.

## Alternatives considered

Tested on 2026-12-16 with `dhi.io/nginx:1.30-alpine3.24`
(`sha256:937495a307fdb1c3586a52770104487b47c8a3fe4df1f6d95b06407e15b653aa`) and
`dhi.io/nginx:1.30-alpine3.24-dev`
(`sha256:6b06528d4b3329f54beb4f3dbfb5f9a13a0d08caadae2d4424983f27d3db9277`), both nginx 1.30.9 on
Alpine 3.24, by building the gateway Dockerfile on each and inspecting the result.

| Alternative | Outcome | Reason |
| --- | --- | --- |
| `dhi.io/nginx:1.30-alpine3.24` (runtime variant) | Rejected | Its entrypoint is `nginx` and it has no `envsubst` and no `/docker-entrypoint.d`, so the template is never rendered. With the gateway template copied in, `nginx -T` loads only `nginx.conf` and the modules: no `/api` or `/adminapi` locations. Meeting FR-NET-4 would mean adding our own templating to an image built to have none. |
| `dhi.io/nginx:1.30-alpine3.24-dev` | Rejected | It renders the template (same `20-envsubst-on-templates.sh`), but it runs as user `0` (root) and includes `apk`. That is a weaker runtime than the current image, which runs as `101`. |
| `nginx/nginx-unprivileged:1.30.9-alpine3.24` alone | Rejected | Fixes CVE-2026-123007, but leaves the three high `busybox` findings until nginx rebuilds its image. |
| `nginx/nginx-unprivileged:1.30.9-alpine3.24` with `apk upgrade` | **Chosen** | Keeps the template behavior and user `101`; Trivy reports 0 critical, high, medium or low findings on both gateway images. |

Other differences observed in the DHI images, not deciding factors on their own:

- They listen on `8080` by default. The gateway template listens on `80` and `443`.
- Pulling from `dhi.io` requires `docker login dhi.io`; anonymous pulls fail. Every local build and the publish
  workflows would need Docker credentials.
- Trivy found no packages in either DHI image, so it could not compare them with the current image. Docker's
  documentation says DHI publishes SBOMs as separate attestations; that was not checked.

## Consequences

- Users see no change: the image names, the `*_VIRTUAL_NAME` variables, the ports and the user (`101`) stay as
  they were.
- Trivy on the gateway images, critical/high/medium/low: `3/37/33/31` on `main`, `0/3/1/0` after moving to
  `nginx/nginx-unprivileged:1.30.9-alpine3.24`, and `0/0/0/0` with `apk upgrade`.
- The build is no longer fully reproducible from the digest: two builds of the same commit can install
  different Alpine package versions. The nginx version still comes from the pinned base image.
- Dependabot keeps proposing `nginx/nginx-unprivileged` updates for the `FROM` line. Package fixes between those
  updates arrive only when the image is rebuilt.

## Known limitations

These options were not tried. They are where to start if DHI is re-evaluated:

- Build on the DHI runtime variant and copy `envsubst` and the entrypoint scripts from the `-dev` variant in a
  multi-stage build.
- Run the `-dev` variant as a non-root user, with `/etc/nginx/conf.d` writable by that user.
- Drop the `*_VIRTUAL_NAME` variables and bake a fixed configuration into the runtime variant. This changes
  FR-NET-4 and breaks anyone who sets those variables.
- Compare vulnerability results using the DHI SBOM attestations instead of a Trivy scan of the image.

## References

- [DEVOPS-222](https://edfi.atlassian.net/browse/DEVOPS-222) — update base images to reduce vulnerabilities
- [#219](https://github.com/Ed-Fi-Exchange-OSS/Ed-Fi-ODS-Docker/pull/219) — the base image change and
  `apk upgrade`
- [Docker Hardened Images: nginx](https://hub.docker.com/hardened-images/catalog/dhi/nginx) — image variants,
  templating in the `-dev` variant, default port
- [nginx security advisories](https://nginx.org/en/security_advisories.html) — CVE-2026-123007, fixed in 1.30.7+
  and 1.31.9+
