#!/usr/bin/env bash
# Redeploys the entire pqeid POC stack from scratch on a fresh machine/checkout - the
# "the machine died, start over from the git repo alone" scenario. Automates the whole
# deployment: brings up all docker services, seeds the business partner, generates fresh
# composite ML-DSA-65-ES256 DIDs
# for issuer/verifier (or reuses ones already present, e.g. from a partial
# backup), writes docker/swiyu-issuer/.env and docker/swiyu-verifier/.env, and restarts
# those two services with the real DID config.
#
# By design this project does NOT back up docker/*/.env, issuer-keys/ or
# verifier-keys-local/ (all gitignored) - it's a research POC, database state and DIDs are
# cheap to regenerate. TLS certs (docker/reverse-proxy/ssl/) and everything under repos/
# and docker/ are tracked in git and come back with a normal `git clone --recurse-submodules`.
#
# Requires: docker + docker compose (run with sudo), `git`, `python3`, `psql`, `openssl`,
# `curl`, `jq`, and DNS for *.pqeid.g-roch.ch already pointing at this machine (see the
# README, section 1). Safe to
# re-run: each step is idempotent (skips DID generation if a DID log already exists,
# ON CONFLICT DO NOTHING for the business partner row, etc.).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

BUSINESS_ENTITY_ID="${BUSINESS_ENTITY_ID:-b38a801c-f949-4332-b109-fb223477aa2c}"
OAUTH_CLIENT="${OAUTH_CLIENT:-pqeid-poc-client}"
OAUTH_SECRET="${OAUTH_SECRET:-secret}"
TOKEN_URL="${TOKEN_URL:-http://localhost:8180/jeap-oauth-mock-server/oauth2/token}"
CORE_API="${CORE_API:-http://localhost:8200}"
IDENTIFIER_REG_URL="${IDENTIFIER_REG_URL:-https://identifier-reg.pqeid.g-roch.ch}"

# Hybrid signature: the issuer/verifier DID keys are composite ML-DSA-65-ES256, the only
# algorithm the stack accepts (contract phase.
SIGNING_ALG="ML-DSA-65-ES256"
DID_METHOD="did:webvh:1.0-pqeid"


# `docker` needs root on this machine - prefixed with sudo so the rest of the script (git,
# psql, curl, openssl) doesn't need to run as root at all.
DOCKER="sudo docker"
COMPOSE="sudo docker compose"

step() { echo; echo "==> $*"; }

# Polls a URL (HEAD-tolerant GET) until it returns any HTTP response, up to a timeout.
wait_for_http() {
    local url="$1" timeout="${2:-300}" waited=0
    until curl -sk -o /dev/null -w '' "$url" 2>/dev/null; do
        if (( waited >= timeout )); then
            echo "Timeout waiting for $url" >&2
            return 1
        fi
        sleep 5
        waited=$((waited + 5))
    done
}

get_oauth_token() {
    curl -s -X POST "$TOKEN_URL" \
        -u "$OAUTH_CLIENT:$OAUTH_SECRET" -d grant_type=client_credentials \
        | python3 -c "import sys,json; print(json.load(sys.stdin)['access_token'])"
}

# Hybrid: <dir>/<kid> (PEM for .env) + <dir>/<kid>.pub (PEM for didtoolbox), composite keys.
# They come from BouncyCastle (OpenSSL has no composites); the script refuses to overwrite keys.
gen_signing_keypair() {
    local dir="$1" kid="$2"
    DOCKER="$DOCKER" scripts/gen-composite-key.sh "$dir" "$kid"
}


step "1/9 Initialisation des sous-modules git"
git submodule update --init --recursive

step "2/9 Build + démarrage de toute l'infrastructure"
# The ML-DSA patch to repos/didresolver is picked up here without any extra step: each of
# swiyu-issuer/swiyu-verifier/swiyu-core-business-service's Dockerfile has its own
# "didresolver-build" stage that runs `./gradlew publishToMavenLocal` on
# repos/didresolver-kotlin's ALREADY-COMMITTED generated Kotlin/JNA bindings + native lib
# (no Rust toolchain needed in Docker). scripts/build-didresolver.sh is only needed when
# actively developing repos/didresolver itself (regenerate bindings from new Rust source,
# then commit them) - a disaster recovery starts from a clean git clone where those
# bindings are already in sync, so it's out of scope here.
# docker compose refuses to start if an env_file is missing; the real .env files are
# written in step 8, so create empty placeholders now if they don't exist yet.
for svc in swiyu-issuer swiyu-verifier; do
    [[ -f docker/$svc/.env ]] || { touch "docker/$svc/.env"; }
done
$COMPOSE up -d --build

step "3/9 Attente de la disponibilité des services critiques"
wait_for_http "$CORE_API/actuator/health"
wait_for_http "http://localhost:8180/jeap-oauth-mock-server/.well-known/jwks.json"
wait_for_http "http://localhost:8190/actuator/health"
wait_for_http "http://localhost:8290/actuator/health"

step "4/9 Seed du business partner (idempotent)"
PGPASSWORD=secret psql -h localhost -p 5432 -U postgres -d bj_swiyu_ti_ctrl_core_db -c \
    "INSERT INTO data.business_entity (id, contact_email, type, created_by, created_at, last_modified_by, last_modified_at) VALUES ('$BUSINESS_ENTITY_ID', 'poc@example.com', 'BUSINESS', 'disaster-recovery-script', now(), 'disaster-recovery-script', now()) ON CONFLICT DO NOTHING;"

step "5/9 Build de l'image didtoolbox"
$DOCKER build -f docker/didtoolbox/Dockerfile -t didtoolbox-poc .

# gen-composite-key.sh runs BouncyCastle from this image's Maven cache
$DOCKER build -f docker/swiyu-issuer/Dockerfile --target nimbus-build -t pqeid-nimbus-build .

step "6/9 DID de l'issuer ($SIGNING_ALG assert-key-01 + auth-key-01)"
if [[ -s issuer-keys/didlog.jsonl ]]; then
    echo "  issuer-keys/didlog.jsonl already present, reusing it."
else
    mkdir -p issuer-keys
    TOKEN=$(get_oauth_token)
    ID=$(curl -s -X POST "$CORE_API/api/v1/identifier/business-entities/$BUSINESS_ENTITY_ID/identifier-entries/" \
        -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d '{}' \
        | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])")
    echo "  Reserved identifier slot: $ID"

    for kid in assert-key-01 auth-key-01; do
        gen_signing_keypair issuer-keys "$kid"
    done

    $DOCKER run --rm -v "$PWD/issuer-keys:/app/.didtoolbox" didtoolbox-poc create -m "$DID_METHOD" \
        --identifier-registry-url "$IDENTIFIER_REG_URL/api/v1/did/$ID" \
        --assert "assert-key-01,/app/.didtoolbox/assert-key-01.pub" \
        --auth "auth-key-01,/app/.didtoolbox/auth-key-01.pub" \
        > issuer-keys/didlog.jsonl

    curl -s -X PUT "$CORE_API/api/v1/identifier/business-entities/$BUSINESS_ENTITY_ID/identifier-entries/$ID" \
        -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/jsonl+json" \
        --data-binary @issuer-keys/didlog.jsonl
fi
ISSUER_ID=$(jq -r '.state.id' issuer-keys/didlog.jsonl)
echo "  ISSUER_ID=$ISSUER_ID"

step "7/9 DID du verifier ($SIGNING_ALG auth-key-01 + assert-key-01)"
if [[ -s verifier-keys-local/didlog.jsonl ]]; then
    echo "  verifier-keys-local/didlog.jsonl already present, reusing it."
else
    mkdir -p verifier-keys-local
    TOKEN=$(get_oauth_token)
    ID=$(curl -s -X POST "$CORE_API/api/v1/identifier/business-entities/$BUSINESS_ENTITY_ID/identifier-entries/" \
        -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d '{}' \
        | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])")
    echo "  Reserved identifier slot: $ID"

    # PQEID: assert-key-01 too, otherwise didtoolbox generates a classical EC P-256 one by default
    for kid in assert-key-01 auth-key-01; do
        gen_signing_keypair verifier-keys-local "$kid"
    done

    $DOCKER run --rm -v "$PWD/verifier-keys-local:/app/.didtoolbox" didtoolbox-poc create -m "$DID_METHOD" \
        --identifier-registry-url "$IDENTIFIER_REG_URL/api/v1/did/$ID" \
        --assert "assert-key-01,/app/.didtoolbox/assert-key-01.pub" \
        --auth "auth-key-01,/app/.didtoolbox/auth-key-01.pub" \
        > verifier-keys-local/didlog.jsonl

    curl -s -X PUT "$CORE_API/api/v1/identifier/business-entities/$BUSINESS_ENTITY_ID/identifier-entries/$ID" \
        -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/jsonl+json" \
        --data-binary @verifier-keys-local/didlog.jsonl
fi
VERIFIER_DID=$(jq -r '.state.id' verifier-keys-local/didlog.jsonl)
echo "  VERIFIER_DID=$VERIFIER_DID"

step "8/9 Génération des .env"
cat > docker/swiyu-issuer/.env <<EOF
# Generated by scripts/disaster-recovery.sh - gitignored, do not commit.
EXTERNAL_URL="https://issuer.pqeid.g-roch.ch"
SPRING_APPLICATION_NAME="issuer-pqeid"

ISSUER_ID="$ISSUER_ID"

DID_STATUS_LIST_VERIFICATION_METHOD="${ISSUER_ID}#assert-key-01"
STATUS_LIST_KEY="
$(cat issuer-keys/assert-key-01)
"
SWIYU_PARTNER_ID="$BUSINESS_ENTITY_ID"
SWIYU_STATUS_REGISTRY_CUSTOMER_KEY="$OAUTH_CLIENT"
SWIYU_STATUS_REGISTRY_CUSTOMER_SECRET="$OAUTH_SECRET"

SWIYU_STATUS_REGISTRY_TOKEN_URL="http://jeap-oauth-mock-server:8180/jeap-oauth-mock-server/oauth2/token"
SWIYU_STATUS_REGISTRY_API_URL="http://swiyu-core-business-service:8200"

DID_SDJWT_VERIFICATION_METHOD="${ISSUER_ID}#assert-key-01"
SDJWT_KEY="
$(cat issuer-keys/assert-key-01)
"
EOF
echo "  Wrote docker/swiyu-issuer/.env"

cat > docker/swiyu-verifier/.env <<EOF
# Generated by scripts/disaster-recovery.sh - gitignored, do not commit.
EXTERNAL_URL="https://verifier.pqeid.g-roch.ch"
VERIFIER_DID="$VERIFIER_DID"
DID_VERIFICATION_METHOD="${VERIFIER_DID}#auth-key-01"

SIGNING_KEY="
$(cat verifier-keys-local/auth-key-01)
"
EOF
echo "  Wrote docker/swiyu-verifier/.env"

python3 - "$VERIFIER_DID" <<'PYEOF'
import json, sys
did = sys.argv[1]
path = "docker/swiyu-verifier/config/verifier_metadata.json"
with open(path) as f:
    data = json.load(f)
data["client_id"] = did
with open(path, "w") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
PYEOF
echo "  Updated docker/swiyu-verifier/config/verifier_metadata.json client_id"

python3 - "$SIGNING_ALG" <<'PYEOF'
import json, re, sys
signing = sys.argv[1]
accepted = ["ML-DSA-65-ES256"]  # contract phase: the composite only
as_json = lambda xs: "[" + ", ".join(json.dumps(x) for x in xs) + "]"

# issuer: tracked, hand-formatted file, so only the two algorithm arrays are replaced (no reformatting)
p = "docker/swiyu-issuer/config/issuer_metadata.json"
s = open(p).read()
s, n1 = re.subn(r'("credential_signing_alg_values_supported":\s*)\[[^\]]*\]', lambda m: m.group(1) + as_json([signing]), s)
s, n2 = re.subn(r'("proof_signing_alg_values_supported":\s*)\[[^\]]*\]', lambda m: m.group(1) + as_json(accepted), s)
assert n1 >= 1 and n2 >= 1, (n1, n2)
json.loads(s)
open(p, "w").write(s)

# verifier: already rewritten by this script (client_id), same formatting as above
p = "docker/swiyu-verifier/config/verifier_metadata.json"
d = json.load(open(p))
d["vp_formats"]["jwt_vp"]["alg"] = accepted
with open(p, "w") as f:
    json.dump(d, f, indent=2)
    f.write("\n")
print(f"  metadata: issuer signs {signing}; holder keys accepted {accepted}")
PYEOF

step "9/9 Redémarrage issuer + verifier, puis du reverse-proxy (cache DNS nginx)"
$COMPOSE up -d --build --force-recreate swiyu-issuer-service swiyu-verifier-service
sleep 5
$COMPOSE restart reverse-proxy
sleep 5

wait_for_http "http://localhost:8080/actuator/health"
wait_for_http "http://localhost:8083/actuator/health"

echo
echo "=== Santé finale ==="
curl -s http://localhost:8080/actuator/health | python3 -m json.tool | head -5
echo "---"
curl -s http://localhost:8083/actuator/health | python3 -c "
import sys, json
d = json.load(sys.stdin)
skv = d.get('components', {}).get('verifier', {}).get('details', {}).get('signingKeyVerification', {})
print('signingKeyVerification:', 'UP (no error)' if 'signingError' not in skv else 'DOWN: ' + skv['signingError'])
"

echo
echo "Terminé. Pour valider le round-trip complet :"
echo "  bash scripts/issue-credential.sh   # puis coller le deeplink dans https://wallet.pqeid.g-roch.ch"
echo "  bash scripts/verify-credential.sh"
