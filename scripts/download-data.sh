#!/usr/bin/env bash
set -euo pipefail

# Stream 1 month of NYC TLC HVFHV Parquet, Citi Bike CSVs, and taxi zone lookup
# into s3://${S3_BUCKET}/raw/. Run on EC2 (uses the EC2 IAM role via aws cli).
#
# Usage: ./scripts/download-data.sh 2025-01

MONTH="${1:?Usage: $0 YYYY-MM (e.g. 2025-01)}"
: "${S3_BUCKET:?S3_BUCKET must be set (export from .env)}"

if [[ ! "${MONTH}" =~ ^[0-9]{4}-[0-9]{2}$ ]]; then
  echo "Invalid month '${MONTH}': expected YYYY-MM (e.g. 2025-01)" >&2
  exit 1
fi

YYYYMM="${MONTH/-/}"

HVFHV_URL="https://d37ci6vzurychx.cloudfront.net/trip-data/fhvhv_tripdata_${MONTH}.parquet"
HVFHV_S3="s3://${S3_BUCKET}/raw/hvfhv/${MONTH}/fhvhv_tripdata_${MONTH}.parquet"

ZONES_URL="https://d37ci6vzurychx.cloudfront.net/misc/taxi+_zone_lookup.csv"
ZONES_S3="s3://${S3_BUCKET}/raw/zones/taxi_zone_lookup.csv"

CITIBIKE_URL="https://s3.amazonaws.com/tripdata/${YYYYMM}-citibike-tripdata.zip"
CITIBIKE_S3_PREFIX="s3://${S3_BUCKET}/raw/citibike/${MONTH}/"

# 1. HVFHV Parquet — stream straight to S3 without writing to local disk
if aws s3 ls "${HVFHV_S3}" >/dev/null 2>&1; then
  echo "HVFHV ${MONTH} already exists at ${HVFHV_S3}, skipping."
else
  echo "Streaming HVFHV ${MONTH} -> ${HVFHV_S3}..."
  curl -fsSL "${HVFHV_URL}" | aws s3 cp - "${HVFHV_S3}"
fi

# 2. Taxi zone lookup CSV — stream straight to S3
if aws s3 ls "${ZONES_S3}" >/dev/null 2>&1; then
  echo "Taxi zone lookup already exists at ${ZONES_S3}, skipping."
else
  echo "Streaming taxi zone lookup -> ${ZONES_S3}..."
  curl -fsSL "${ZONES_URL}" | aws s3 cp - "${ZONES_S3}"
fi

# 3. Citi Bike monthly ZIP — unzip in a temp dir (cleaned on exit) because
#    Spark cannot read multi-CSV .zip archives directly, then upload CSVs to S3.
if [ -n "$(aws s3 ls "${CITIBIKE_S3_PREFIX}" 2>/dev/null || true)" ]; then
  echo "Citi Bike ${MONTH} already exists at ${CITIBIKE_S3_PREFIX}, skipping."
else
  TMPDIR=$(mktemp -d)
  trap 'rm -rf "${TMPDIR}"' EXIT

  echo "Downloading and extracting Citi Bike ${MONTH}..."
  curl -fsSL -o "${TMPDIR}/citibike.zip" "${CITIBIKE_URL}"
  unzip -q "${TMPDIR}/citibike.zip" -d "${TMPDIR}/out"

  # Upload only real CSVs (skip any __MACOSX metadata files)
  find "${TMPDIR}/out" -type f -name '*.csv' ! -path '*/__MACOSX/*' -print0 | \
    while IFS= read -r -d '' csv_file; do
      filename=$(basename "${csv_file}")
      echo "Uploading ${filename} -> ${CITIBIKE_S3_PREFIX}${filename}..."
      aws s3 cp "${csv_file}" "${CITIBIKE_S3_PREFIX}${filename}"
    done
fi

echo "Raw data for ${MONTH} ready in s3://${S3_BUCKET}/raw/."
