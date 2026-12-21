#!/bin/sh
# ============================================================================
# CLEANUP-DOCKER.SH - Report Docker disk usage without affecting other apps
# ============================================================================
set -eu

echo "Docker disk usage for the entire NAS (report only; nothing will be deleted):"
docker system df -v
