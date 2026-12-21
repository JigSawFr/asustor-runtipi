#!/bin/sh
# ============================================================================
# PRE-INSTALL.SH - Pre-installation tasks for Runtipi
# This script must remain POSIX/sh compatible for ADM 5.x (BusyBox/ash)
# ============================================================================
set -eu

# Initialize logging (common.sh not available yet during first install)
RUNTIPI_PATH="/share/Docker/RunTipi"
RUNTIPI_LOG_DIR="$RUNTIPI_PATH/logs"
RUNTIPI_LOG="$RUNTIPI_LOG_DIR/package.log"
BACKUP_DIR="$RUNTIPI_PATH/backup"

# Ensure log directory exists
mkdir -p "$RUNTIPI_LOG_DIR"

# Logging helpers
_timestamp() { date '+%Y-%m-%d %H:%M:%S'; }
log_info()    { echo "$(_timestamp) ℹ️  $1" >> "$RUNTIPI_LOG"; }
log_success() { echo "$(_timestamp) ✅ $1" >> "$RUNTIPI_LOG"; }
log_warn()    { echo "$(_timestamp) ⚠️  $1" >> "$RUNTIPI_LOG"; }
log_error()   { echo "$(_timestamp) ❌ $1" >> "$RUNTIPI_LOG"; }

echo "" >> "$RUNTIPI_LOG"
echo "$(_timestamp) ╔══════════════════════════════════════════════════════════════╗" >> "$RUNTIPI_LOG"
echo "$(_timestamp) ║  📦 PRE-INSTALL - Runtipi v${APKG_PKG_VER}" >> "$RUNTIPI_LOG"
echo "$(_timestamp) ╚══════════════════════════════════════════════════════════════╝" >> "$RUNTIPI_LOG"

# ============================================================================
# 🔍 DEPENDENCY CHECK
# ============================================================================
echo "" >> "$RUNTIPI_LOG"
log_info "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
log_info "🔍 CHECK DEPENDENCIES"
log_info "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if ! command -v docker >/dev/null 2>&1; then
    log_error "Docker is not installed"
    exit 1
fi
log_success "Docker found"

# ============================================================================
# 💾 PRE-UPGRADE BACKUP
# ============================================================================
echo "" >> "$RUNTIPI_LOG"
log_info "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
log_info "💾 BACKUP CHECK"
log_info "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

cd "$RUNTIPI_PATH"
set --
for item in .env state traefik user-config; do
    if [ -e "$item" ]; then
        set -- "$@" "$item"
    fi
done
if [ "$#" -gt 0 ]; then
    log_info "Upgrade detected - Creating pre-upgrade backup..."
    TS=$(date +%Y%m%d%H%M%S)
    PRE_BACKUP="$BACKUP_DIR/runtipi-pre-upgrade-$TS.tar.gz"
    mkdir -p "$BACKUP_DIR"
    
    # Publish only a complete backup, never a partial archive.
    if ! (umask 077; tar czf "$PRE_BACKUP.tmp" "$@") 2>> "$RUNTIPI_LOG" ||
        ! mv "$PRE_BACKUP.tmp" "$PRE_BACKUP"; then
        log_error "Pre-upgrade backup failed; aborting installation"
        rm -f "$PRE_BACKUP.tmp"
        exit 1
    fi
    log_success "Pre-upgrade backup: $PRE_BACKUP"
    find "$BACKUP_DIR" -name "runtipi-pre-upgrade-*.tar.gz" -type f | \
        sort -r | tail -n +4 | while read -r old; do rm -f "$old"; done
elif [ -f "$APKG_PKG_DIR/VERSION" ]; then
    log_error "Existing installation has no accessible configuration to back up; aborting upgrade"
    exit 1
else
    log_info "Fresh install detected - no backup needed"
fi

# ============================================================================
# 🐳 DOCKER IMAGES PRE-PULL
# ============================================================================
echo "" >> "$RUNTIPI_LOG"
log_info "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
log_info "🐳 PULL DOCKER IMAGES"
log_info "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

pull_image() {
    image="$1"
    name="$2"
    if docker pull -q "$image" >/dev/null 2>&1; then
        log_success "  $name pulled"
    else
        log_warn "  $name (will retry at start)"
    fi
}

pull_image "traefik:v3.6.7" "Traefik"
pull_image "postgres:14" "PostgreSQL"
pull_image "rabbitmq:4-alpine" "RabbitMQ"

# Extract base version (remove .devN or .rN suffix for dev/revision builds)
# 4.6.5.dev3 -> 4.6.5, 4.6.5.r1 -> 4.6.5, 4.6.5 -> 4.6.5
RUNTIPI_VERSION=$(printf '%s\n' "$APKG_PKG_VER" | sed 's/\.dev[0-9][0-9]*$//;s/\.r[0-9][0-9]*$//')
pull_image "ghcr.io/runtipi/runtipi:v${RUNTIPI_VERSION}" "Runtipi"

# ============================================================================
# ✅ COMPLETE
# ============================================================================
echo "" >> "$RUNTIPI_LOG"
log_success "🎉 Pre-install completed successfully!"
echo "" >> "$RUNTIPI_LOG"

exit 0
