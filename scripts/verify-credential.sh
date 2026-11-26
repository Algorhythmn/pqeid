#!/usr/bin/env bash
# Creates a verification request on the local swiyu-verifier, prints the deeplink, waits
# for Enter, then fetches and prints the verification result. Based on docs/_index.md.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
set -a
source "$SCRIPT_DIR/../docker/swiyu-issuer/.env"
set +a

VERIFIER_URL="http://localhost:8083"

RESPONSE=$(curl -s -X POST "$VERIFIER_URL/management/api/verifications" \
  -H 'Content-Type: application/json' \
  -d "{
    \"accepted_issuer_dids\": [\"$ISSUER_ID\"],
    \"response_mode\": \"direct_post.jwt\",
    \"dcql_query\": {
      \"credentials\": [{
        \"id\": \"test_credential\",
        \"format\": \"dc+sd-jwt\",
        \"meta\": {\"vct_values\": [\"betaid-sdjw-v2\"]},
        \"claims\": [
          {\"path\": [\"given_name\"]},
          {\"path\": [\"family_name\"]},
          {\"path\": [\"birth_date\"]}
        ],
        \"require_cryptographic_holder_binding\": true
      }]
    }
  }")

VERIFICATION_ID=$(echo "$RESPONSE" | jq -r '.id')
echo "$RESPONSE" | jq -r '.verification_deeplink'

read -r -p "Appuie sur Entrée une fois la présentation faite dans le wallet..."

curl -s "$VERIFIER_URL/management/api/verifications/$VERIFICATION_ID" | jq .
