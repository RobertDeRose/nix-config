
## macOS temporary files

- `/private/tmp` (including the session scratchpad) is wiped on reboot.

## macOS containers

- Docker Desktop is intentionally not installed. For any container work, use Apple's `container` CLI
  (`container run`, `container build`, `container image pull`, ...) instead of `docker`.
- For Docker Compose work, use the `container compose` plugin (`container compose up -d`,
  `container compose ps`, ...) instead of `docker compose` or `docker-compose`.
- Do not install, start, or suggest reinstalling Docker Desktop.
