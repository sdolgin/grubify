#!/bin/sh
set -eu
if [ -z "${APPLICATIONINSIGHTS_CONNECTION_STRING:-}" ]; then
    echo "Application Insights not configured; browser telemetry disabled." >&2
    exit 0
fi

# Only publish the SDK's public ingestion settings, never the entire environment value.
fields=$(printf '%s' "$APPLICATIONINSIGHTS_CONNECTION_STRING" | tr ';' '\n')
key=$(printf '%s\n' "$fields" | sed -n 's/^InstrumentationKey=//p')
endpoint=$(printf '%s\n' "$fields" | sed -n 's/^IngestionEndpoint=//p')
if ! printf '%s\n' "$key" | grep -Eq '^[a-fA-F0-9-]{36}$' ||
   ! printf '%s\n' "$endpoint" | grep -Eq '^https://[a-zA-Z0-9.-]+\.applicationinsights\.azure\.com/?$'; then
    echo "Invalid Azure Monitor browser ingestion configuration." >&2
    exit 1
fi
sed -i "s|__GRUBIFY_TELEMETRY__|InstrumentationKey=$key;IngestionEndpoint=$endpoint|g" /usr/share/nginx/html/index.html
