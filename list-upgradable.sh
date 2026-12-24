#!/usr/bin/env bash
set -euo pipefail

SHOW_ALL=0

usage() {
    echo "Usage: $0 [-a] <container_name_or_id>" >&2
    echo "  -a    List all installed packages (default: upgradable packages only)" >&2
    exit 1
}

# Parse options
while getopts ":a" opt; do
    case "$opt" in
        a) SHOW_ALL=1 ;;
        *) usage ;;
    esac
done
shift $((OPTIND - 1))

# Check remaining arguments
if [ $# -lt 1 ]; then
    usage
fi

CONTAINER_NAME="$1"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AUTH_FILE="${SCRIPT_DIR}/apt-config/bhf.conf"

# Verify that the auth file exists
if [ ! -f "$AUTH_FILE" ]; then
    echo "Error: Auth file not found: $AUTH_FILE" >&2
    exit 1
fi

# Get the exact image name used by the target container
IMAGE_NAME=$(docker inspect -f '{{.Config.Image}}' "$CONTAINER_NAME")

if [ "$SHOW_ALL" -eq 1 ]; then
    echo "=== All Installed Packages ($CONTAINER_NAME / image: $IMAGE_NAME) ==="
else
    echo "=== Upgradable Packages ($CONTAINER_NAME / image: $IMAGE_NAME) ==="
fi

# Run a temporary container with host network to check packages
docker run --rm -i --network host \
    -e SHOW_ALL="$SHOW_ALL" \
    -v "${AUTH_FILE}:/etc/apt/auth.conf.d/bhf.conf:ro" \
    "$IMAGE_NAME" \
    sh -s << 'EOF'
apt-get update -qq
{
    apt list --upgradable 2>/dev/null | sed '1d; s/^/UPG /'
    dpkg-query -W -f='INS ${Package} ${Version}\n'
} | awk -v show_all="$SHOW_ALL" '
    $1 == "UPG" {
        pkg = $2; sub(/\/.*/, "", pkg)
        new_ver[pkg] = $3
    }
    $1 == "INS" {
        pkg = $2; cur_ver = $3
        if (pkg in new_ver) {
            printf "%-35s %s -> %s\n", pkg, cur_ver, new_ver[pkg]
        } else if (show_all == 1) {
            printf "%-35s %s\n", pkg, cur_ver
        }
    }
'
EOF
