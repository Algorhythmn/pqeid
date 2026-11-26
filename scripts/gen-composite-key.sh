#!/usr/bin/env bash
# PQEID: generate a composite ML-DSA-65-ES256 key pair (BouncyCastle; OpenSSL 3.5 has no
# LAMPS composites). Same file convention as disaster-recovery.sh's gen_mldsa_keypair:
#   <dir>/<kid>      PRIVATE + PUBLIC PEM blocks  -> .env (SDJWT_KEY, SIGNING_KEY, ...)
#   <dir>/<kid>.pub  PUBLIC PEM block             -> didtoolbox --assert / --auth
# usage: scripts/gen-composite-key.sh <dir> <kid>
# Needs the image from: docker build -f docker/swiyu-issuer/Dockerfile --target nimbus-build
set -euo pipefail
dir=${1:?usage: $0 <dir> <kid>}
kid=${2:?usage: $0 <dir> <kid>}
IMAGE="${KEYGEN_IMAGE:-pqeid-nimbus-build}"
DOCKER="${DOCKER:-sudo docker}"
src=$(cd "$(dirname "$0")/keygen" && pwd)
mkdir -p "$dir"
abs=$(cd "$dir" && pwd)

if [ -e "$abs/$kid" ] || [ -e "$abs/$kid.pub" ]; then
    echo "refusing to overwrite $abs/$kid(.pub)" >&2; exit 3
fi

$DOCKER run --rm -v "$abs:/keys" -v "$src:/src:ro" "$IMAGE" sh -c '
  CP=$(ls /root/.m2/repository/org/bouncycastle/bc*-jdk18on/1.84/*.jar | tr "\n" ":")
  java -cp "$CP" /src/GenCompositeKey.java "/keys/$0"' "$kid"

# the container ran as root: give the files back to the caller, private key owner-only
sudo chown "$(id -u):$(id -g)" "$abs/$kid" "$abs/$kid.pub"
chmod 600 "$abs/$kid"
chmod 644 "$abs/$kid.pub"