#!/usr/bin/env bash
# Runs a command against the local Docker services. The secrets hold the host names of the server, which do not exist on this computer.
set -eu

export DATABASE_URL="${DATABASE_URL/@postgres:/@127.0.0.1:}"
export REDIS_URL="${REDIS_URL/@redis:/@127.0.0.1:}"

# The app on this computer uses this address, and sends it as the Origin of its two-step and passkey cookies.
export BETTER_AUTH_URL=http://localhost:8000
export ALLOW_INSECURE_ORIGINS=true

exec "$@"
