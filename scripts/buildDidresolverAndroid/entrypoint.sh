#!/usr/bin/env bash
set -euo pipefail

# Expected volume mounts (set by docker-build.sh, can be overridden):
#   /workspace/src  -> the pqeid-didresolver Rust source repo (read/write; cargo needs to write target/)
#   /workspace/out  -> where the generated bindings-repo tree is written on the host
SRC_DIR="${SRC_DIR:-/workspace/src}"
OUT_DIR="${OUT_DIR:-/workspace/out}"
PARENT_PACKAGE_NAME="${PARENT_PACKAGE_NAME:-ch.admin.eid.didresolver}"

if [ ! -d "${SRC_DIR}" ]; then
    echo "ERROR: SRC_DIR '${SRC_DIR}' not found. Mount your didresolver Rust repo there." >&2
    exit 1
fi

cd "${SRC_DIR}"

repo_root="${OUT_DIR}/didresolver-android/src/main"
jni_libs="${repo_root}/jniLibs"
rust_lib=libdidresolver.so

mkdir -p "${jni_libs}" "${repo_root}/kotlin"

echo ">>"; echo ">> cargo clean + build (host target, sanity check)"; echo ">>"
cargo clean
cargo build --release

echo ">>"; echo ">> Build Java Native Interface (JNI) libraries for Android"; echo ">>"
cargo ndk -o "${jni_libs}" --manifest-path ./Cargo.toml \
    -t armeabi-v7a -t arm64-v8a -t x86 -t x86_64 build --release

# Get rid of any irrelevant SO file, as extra SO files might be generated as well
find "${jni_libs}" -name '*-[0-9a-z]*.so' -delete || true

echo ">>"; echo ">> Generate (UniFFI) language bindings for Kotlin Android"; echo ">>"

# Adjust every 'uniffi.toml' from its '.tmpl' counterpart to produce
# Android-compliant Kotlin bindings.
# CAUTION: assumes every uniffi.toml is accompanied by a uniffi.toml.tmpl file.
while IFS= read -r -d '' f; do
    sed \
        -e 's/ANDROID_VALUE/true/g' \
        -e 's/ANDROID_CLEANER_VALUE/true/g' \
        -e "s/PARENT_PACKAGE_NAME_VALUE/${PARENT_PACKAGE_NAME}/g" \
        -e '/^##/d' \
        "${f}.tmpl" > "${f}"
done < <(find . -name uniffi.toml -print0)

cargo run --bin uniffi-bindgen generate \
    --library "target/release/${rust_lib}" \
    --language kotlin \
    --out-dir "${repo_root}/kotlin"

echo ">>"; echo ">> ELF alignment check"
echo ">>"; echo ">> Shared libraries are reported ALIGNED when their ELF regions are 16 KB or 64 KB aligned."
echo ">> Otherwise they are reported as UNALIGNED."; echo ">>"

objdump_cmd="$("${ANDROID_NDK_LATEST_HOME}/ndk-which" objdump)"

RED="\e[1;31m"; GREEN="\e[1;32m"; PURPLE="\e[1;35m"; COLORS_OFF="\e[0m"
unaligned_libs=()
unaligned_64_bit_libs=()

while IFS= read -r -d '' lib; do
    [[ "$(file "${lib}")" == *"ELF"* ]] || continue
    load="$("${objdump_cmd}" -p "${lib}" | grep LOAD | awk '{ print $NF }' | head -1)"
    if [[ ${load} =~ 2\*\*(1[4-9]|[2-9][0-9]|[1-9][0-9]{2,}) ]]; then
        echo -e ">> ${lib}: ${GREEN}ALIGNED${COLORS_OFF} (${load})"
    else
        echo -e ">> ${lib}: ${RED}UNALIGNED${COLORS_OFF} (${load})"
        unaligned_libs+=("${lib}")
        [[ "$(file "${lib}")" == *"ELF 64"* ]] && unaligned_64_bit_libs+=("${lib}")
    fi
done < <(find "${jni_libs}" -name "${rust_lib}" -print0)

if [ "${#unaligned_libs[@]}" -gt 0 ]; then
    echo -e "${PURPLE}>> Total ${#unaligned_libs[@]} UNALIGNED libs detected, although only 64-bit (arm64-v8a/x86_64) JNI libs need to be aligned.${COLORS_OFF}"
fi

if [ "${#unaligned_64_bit_libs[@]}" -gt 0 ]; then
    echo -e "${RED}>> Total ${#unaligned_64_bit_libs[@]} UNALIGNED 64-bit JNI libs detected: ${unaligned_64_bit_libs[*]}${COLORS_OFF}"
    exit 1
fi

echo -e "${GREEN}>> No UNALIGNED 64-bit JNI libs detected.${COLORS_OFF}"
echo ">>"; echo ">> Done. Bindings written to: ${repo_root}"; echo ">>"
