#!/usr/bin/env bash
# Creates a test credential offer on the local swiyu-issuer and prints the deeplink.
# Based on the commands in docs/_index.md.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
set -a
source "$SCRIPT_DIR/../docker/swiyu-issuer/.env"
set +a

ISSUER_URL="http://localhost:8080"

STATUS_REGISTRY_URL=$(curl -s -X POST "$ISSUER_URL/management/api/status-list" \
  -H 'Content-Type: application/json' \
  -d '{"maxLength": 100000, "config": {"bits": 2}}' | jq -r '.statusRegistryUrl')

curl -s -X POST "$ISSUER_URL/management/api/credentials" \
  -H 'Content-Type: application/json' \
  -d "{
    \"metadata_credential_supported_id\": [\"my-test-vc\"],
    \"credential_subject_data\": {
      \"given_name\": \"Test\",
      \"family_name\": \"User\",
      \"birth_date\": \"1990-01-01\"
    },
    \"offer_validity_seconds\": 86400,
    \"credential_valid_from\": \"2025-01-01T00:00:00Z\",
    \"credential_valid_until\": \"2030-01-01T00:00:00Z\",
    \"status_lists\": [\"$STATUS_REGISTRY_URL\"]
  }" | jq -r '.offer_deeplink'
