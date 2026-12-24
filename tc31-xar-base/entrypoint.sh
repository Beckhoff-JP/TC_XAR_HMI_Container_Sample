#!/bin/sh
# SPDX-License-Identifier: Zero-Clause BSD

# Exit immediately if a command exits with a non-zero status
set -e

# 1. Dynamically generate Routes/mqtt.xml for ADS-over-MQTT
rm -f /etc/TwinCAT/3.1/Target/StaticRoutes.xml

if [ -n "$MQTT_BROKER" ]; then
  cat <<EOF > /etc/TwinCAT/3.1/Target/StaticRoutes.xml
<?xml version="1.0" encoding="utf-8"?>
<TcConfig xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
xsi:noNamespaceSchemaLocation="http://www.beckhoff.com/schemas/2015/12/TcConfig">
<RemoteConnections>
    <Mqtt>
        <Address Port="${MQTT_PORT:-1883}">${MQTT_BROKER}</Address>
        <Topic>${MQTT_TOPIC:-AdsOverMqtt}</Topic>
    </Mqtt>
</RemoteConnections>
</TcConfig>
EOF
fi


# Indicate the script's start for logging purposes
echo "Starting TcSystemServiceUm..."

# Replaces the shell process with the TcSystemServiceUm process, ensuring proper signal handling
exec /usr/bin/TcSystemServiceUm -f 0x7 -i "${AMS_NET_ID}" -p /var/run/TcSystemServiceUm.pid
