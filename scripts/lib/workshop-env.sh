#!/bin/sh
# Host-facing defaults for scripts that talk to the published workshop.
# COMPOSE_PROJECT_NAME, WORKSHOP_PORT, FLAGR_URL, and HEALTH_URL override them.
# The Gate process inside its container still listens on PORT (8080).

workshop_port() {
  printf '%s' "${WORKSHOP_PORT:-8080}"
}

workshop_flagr_url() {
  if [ -n "${FLAGR_URL:-}" ]; then
    printf '%s' "${FLAGR_URL%/}"
    return 0
  fi
  printf 'http://flagr.localhost:%s' "$(workshop_port)"
}

workshop_health_url() {
  if [ -n "${HEALTH_URL:-}" ]; then
    printf '%s' "${HEALTH_URL%/}"
    return 0
  fi
  printf 'http://health.localhost:%s' "$(workshop_port)"
}

# COMPOSE_PROJECT_NAME wins. Otherwise use the name `docker compose config`
# would use (the name field in compose.yaml). Fall back to that file's default.
workshop_project_name() {
  if [ -n "${COMPOSE_PROJECT_NAME:-}" ]; then
    printf '%s' "$COMPOSE_PROJECT_NAME"
    return 0
  fi
  name=$(docker compose config --format json 2>/dev/null | jq -r '.name // empty' 2>/dev/null || true)
  if [ -n "$name" ] && [ "$name" != null ]; then
    printf '%s' "$name"
    return 0
  fi
  printf '%s' 'feature-toggle-workshop'
}
