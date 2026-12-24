#!/bin/sh
set -e

HMI_SERVICE_DIR="/var/lib/tchmisrv/service"
HMI_INSTANCE_DIR="${HMI_SERVICE_DIR}/TcHmiProject"
HMI_BASE_DIR="/etc/TwinCAT/Functions/TF2000-HMI-Server"
PERSIST_CONF_DIR="/persist-conf"
DEFAULTS_DIR="/opt/tchmi-defaults"

mkdir -p "$PERSIST_CONF_DIR"

# 1. Create or seed 'www' directory and symlink it
if [ ! -d "${PERSIST_CONF_DIR}/www" ]; then
    mkdir -p "${PERSIST_CONF_DIR}/www"
fi
rm -rf "${HMI_BASE_DIR}/www"
ln -s "${PERSIST_CONF_DIR}/www" "${HMI_BASE_DIR}/www"

# 2. Seed missing default *.config.json files to PERSIST_CONF_DIR
if [ -d "$DEFAULTS_DIR" ]; then
    cd "$DEFAULTS_DIR"
    find . -type f -iname "*.config.json" | while read -r rel_path; do
        rel_path="${rel_path#./}"
        if [ ! -f "${PERSIST_CONF_DIR}/${rel_path}" ]; then
            mkdir -p "$(dirname "${PERSIST_CONF_DIR}/${rel_path}")"
            cp "${DEFAULTS_DIR}/${rel_path}" "${PERSIST_CONF_DIR}/${rel_path}"
        fi
    done
fi

# 3. Symlink all custom extension directories (not in base_items.list) from PERSIST_CONF_DIR
for item in "$PERSIST_CONF_DIR"/*; do
    [ -e "$item" ] || continue
    name="$(basename "$item")"
    [ "$name" = "www" ] && continue
    if [ -d "$item" ] && ! grep -qx "$name" "${DEFAULTS_DIR}/base_items.list" 2>/dev/null; then
        rm -rf "${HMI_BASE_DIR}/${name}"
        ln -s "$item" "${HMI_BASE_DIR}/${name}"
    fi
done

# 4. Symlink all *.config.json files from PERSIST_CONF_DIR into HMI_BASE_DIR
cd "$PERSIST_CONF_DIR"
find . -type f -iname "*.config.json" | while read -r rel_path; do
    rel_path="${rel_path#./}"
    target_path="${HMI_BASE_DIR}/${rel_path}"
    if [ ! -L "$(dirname "$target_path")" ]; then
        mkdir -p "$(dirname "$target_path")"
        rm -f "$target_path"
        ln -s "${PERSIST_CONF_DIR}/${rel_path}" "$target_path"
    fi
done

# 5. Ensure storage directory exists and fix ownership
mkdir -p "$HMI_INSTANCE_DIR"
chown -R tchmisrv:tchmisrv /var/lib/tchmisrv "$HMI_BASE_DIR" "$PERSIST_CONF_DIR"

# 6. Initialize TF2000 HMI Server on first run only
if [ -z "$(ls -A "$HMI_INSTANCE_DIR" 2>/dev/null)" ]; then
    echo "Initializing TF2000 HMI Server in ${HMI_INSTANCE_DIR}..."
    su -s /bin/sh tchmisrv -c "/usr/bin/TcHmiSrv \
        --storageDir=\"$HMI_INSTANCE_DIR\" \
        --initialize \
        --password=\"${HMI_ADMIN_PASSWORD:-1}\" \
        --endpoint=\"${HMI_HTTP_ENDPOINT:-http://0.0.0.0:2010}\" \
        --endpoint=\"${HMI_HTTPS_ENDPOINT:-https://0.0.0.0:2020}\""
fi

# 7. Apply ALLOWED_ORIGINS if specified
if [ -n "$ALLOWED_ORIGINS" ]; then
    echo "Applying ALLOWED_ORIGINS..."
    su -s /bin/sh tchmisrv -c "/usr/bin/TcHmiSrv \
        --storageDir=\"$HMI_INSTANCE_DIR\" \
        --setConfig='ALLOWED_ORIGINS=${ALLOWED_ORIGINS}'"
fi

# Function to sync newly added extension directories and *.config.json files to PERSIST_CONF_DIR
sync_new_items() {
    echo "Syncing newly generated extensions and configs to ${PERSIST_CONF_DIR}..."
    # Sync any new top-level directories not in base_items.list
    for item in "$HMI_BASE_DIR"/*; do
        [ -e "$item" ] || continue
        name="$(basename "$item")"
        [ "$name" = "www" ] && continue
        if [ -d "$item" ] && [ ! -L "$item" ] && ! grep -qx "$name" "${DEFAULTS_DIR}/base_items.list" 2>/dev/null; then
            cp -r "$item" "${PERSIST_CONF_DIR}/${name}"
        fi
    done

    # Sync any new *.config.json inside standard directories
    cd "$HMI_BASE_DIR"
    find . -type f -iname "*.config.json" | while read -r rel_path; do
        rel_path="${rel_path#./}"
        if [ ! -L "${HMI_BASE_DIR}/${rel_path}" ]; then
            mkdir -p "$(dirname "${PERSIST_CONF_DIR}/${rel_path}")"
            cp "${HMI_BASE_DIR}/${rel_path}" "${PERSIST_CONF_DIR}/${rel_path}"
        fi
    done
}

# Trap SIGTERM/SIGINT to stop TcHmiSrv cleanly and save changes
cleanup() {
    echo "Stopping TcHmiSrv..."
    pkill -TERM -x TcHmiSrv 2>/dev/null || true
    if [ -n "$SRV_PID" ]; then
        wait "$SRV_PID" 2>/dev/null || true
    fi
    sync_new_items
    exit 0
}
trap cleanup TERM INT

# 8. Start TcHmiSrv in background and wait
echo "Starting TcHmiSrv..."
su -s /bin/sh tchmisrv -c "exec /usr/bin/TcHmiSrv --storageDir=\"$HMI_INSTANCE_DIR\"" &
SRV_PID=$!
wait "$SRV_PID"
