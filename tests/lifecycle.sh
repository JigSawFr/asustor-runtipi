#!/bin/sh
set -eu

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export APKG_PKG_DIR="$work" APKG_PKG_VER=4.13.0.r1.dev2
mkdir "$work/CONTROL" "$work/data"
for file in apk/CONTROL/common.sh apk/CONTROL/pre-install.sh scripts/cloudflare-setup.sh scripts/cleanup-docker.sh; do
    sed 's|/share/Docker/RunTipi|$APKG_PKG_DIR/data|g' "$file" > "$work/${file##*/}"
done
cp apk/CONTROL/tipi-compose.yml "$work/CONTROL/"
cd "$work"
export PATH="$work:$PATH"
printf '%s\n' '#!/bin/sh' 'echo "$*" >> "$APKG_PKG_DIR/docker.calls"' > docker
chmod +x docker
sh cleanup-docker.sh
test "$(cat docker.calls)" = 'system df -v'

printf 'NGINX_PORT=8080\nNGINX_PORT_SSL=8443\n' > data/.env
sh pre-install.sh
grep -q 'runtipi:v4.13.0$' docker.calls
tar tzf data/backup/*.tar.gz | grep -qx '.env'
printf '%s\n' '#!/bin/sh' 'exit 1' > tar
chmod +x tar
if sh pre-install.sh; then exit 1; fi
test "$(find data/backup -type f | wc -l)" -eq 1

. ./common.sh
sync_to_appcentral "$work"
check_port_available() { echo "$1" >> checked; test "$1" != 8443; }
if check_required_ports; then exit 1; fi
test "$(cat checked)" = "$(printf '8080\n8443')"
test "$(grep -c NOTIFICATION data/logs/package.log)" = 1
echo 'NGINX_PORT=99999' > .env
if check_required_ports; then exit 1; fi

printf 'test-token\n' | sh cloudflare-setup.sh -e test@example.org -d example.org --token-stdin > output
compose=data/user-config/tipi-compose.yml
grep -q 'CF_DNS_API_TOKEN=test-token' "$compose"
grep -q '/var/lib/postgresql/data' "$compose"
grep -q '/etc/traefik' "$compose"
sh cloudflare-setup.sh --show-config >> output
if grep -q test-token output; then exit 1; fi
sync_to_appcentral "$work"
if [ "$(uname -s)" = Linux ]; then
    for file in "$compose" user-config/tipi-compose.yml data/backup/*.tar.gz; do
        test "$(stat -c %a "$file")" = 600
    done
fi
sh cloudflare-setup.sh --remove
cmp "$compose" CONTROL/tipi-compose.yml
echo '# custom override' >> "$compose"
if sh cloudflare-setup.sh -e test@example.org -d example.org -t replacement; then exit 1; fi
grep -q '^# custom override$' "$compose"
echo "Runtipi lifecycle checks passed"
