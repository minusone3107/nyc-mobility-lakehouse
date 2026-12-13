#!/usr/bin/env bash
set -euo pipefail

: "${CATALOG_URI:?CATALOG_URI must be set}"
: "${S3_BUCKET:?S3_BUCKET must be set}"
: "${AWS_REGION:?AWS_REGION must be set}"

WAREHOUSE_NAME="${WAREHOUSE_NAME:-nyc_mobility}"
WAREHOUSE_PREFIX="${WAREHOUSE_PREFIX:-warehouse}"
LAKEKEEPER_BASE="${CATALOG_URI%/catalog}"

echo "Waiting for Lakekeeper at ${LAKEKEEPER_BASE}..."
for i in $(seq 1 30); do
  if curl -fsS "${LAKEKEEPER_BASE}/health" >/dev/null 2>&1; then
    break
  fi
  if [ "$i" -eq 30 ]; then
    echo "Lakekeeper did not become healthy in time" >&2
    exit 1
  fi
  sleep 2
done

# Bootstrap is a one-time operation; check server info first to stay idempotent.
BOOTSTRAPPED=$(curl -fsS "${LAKEKEEPER_BASE}/management/v1/info" | grep -o '"bootstrapped":true' || true)
if [ -z "${BOOTSTRAPPED}" ]; then
  echo "Bootstrapping Lakekeeper..."
  curl -fsS -X POST "${LAKEKEEPER_BASE}/management/v1/bootstrap" \
    -H "Content-Type: application/json" \
    -d '{"accept-terms-of-use": true}' >/dev/null
else
  echo "Lakekeeper already bootstrapped."
fi

# Create warehouse if it does not already exist.
EXISTING=$(curl -fsS "${LAKEKEEPER_BASE}/management/v1/warehouse" | grep -o "\"name\":\"${WAREHOUSE_NAME}\"" || true)
if [ -n "${EXISTING}" ]; then
  echo "Warehouse '${WAREHOUSE_NAME}' already exists."
  exit 0
fi

echo "Creating warehouse '${WAREHOUSE_NAME}' -> s3://${S3_BUCKET}/${WAREHOUSE_PREFIX} (${AWS_REGION})..."
RESPONSE=$(curl -sS -w "\n%{http_code}" -X POST "${LAKEKEEPER_BASE}/management/v1/warehouse" \
  -H "Content-Type: application/json" \
  -d "{
    \"warehouse-name\": \"${WAREHOUSE_NAME}\",
    \"storage-profile\": {
      \"type\": \"s3\",
      \"bucket\": \"${S3_BUCKET}\",
      \"key-prefix\": \"${WAREHOUSE_PREFIX}\",
      \"region\": \"${AWS_REGION}\",
      \"flavor\": \"aws\",
      \"sts-enabled\": false,
      \"remote-signing-enabled\": true
    },
    \"storage-credential\": {
      \"type\": \"s3\",
      \"credential-type\": \"aws-system-identity\"
    }
  }")

HTTP_CODE=$(printf '%s\n' "${RESPONSE}" | tail -n 1)
BODY=$(printf '%s\n' "${RESPONSE}" | sed '$d')

if [ "${HTTP_CODE}" -lt 200 ] || [ "${HTTP_CODE}" -ge 300 ]; then
  echo "Failed to create warehouse (HTTP ${HTTP_CODE}): ${BODY}" >&2
  exit 1
fi

echo "Warehouse '${WAREHOUSE_NAME}' ready."
