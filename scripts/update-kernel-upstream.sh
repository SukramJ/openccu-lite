#!/bin/bash
# shellcheck source=/dev/null
# openccu-lite: pins the kernel.org longterm kernel of lite's VM product (x86_64-ova) - the newest
# 6.18.y without an argument - and writes its hash from kernel.org's sha256sums.asc into linux.hash
# and linux-headers.hash, once a download of the archive hashes the same. Upstream's configs are
# left to upstream's merges.
# Usage: scripts/update-kernel-upstream.sh [<6.18.n>]
set -e
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/utils/utils.sh"
source "${SCRIPT_DIR}/utils/lite-pin.sh"

CONFIGS=(buildroot-external/configs/x86_64-ova.config)
PACKAGE_NAME="linux"
PROJECT_URL="https://cdn.kernel.org/pub/linux/kernel/v6.x"
CHECKSUM_URL="${PROJECT_URL}/sha256sums.asc"
VAR=BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE
HASH_FILES=("buildroot-external/patches/${PACKAGE_NAME}/${PACKAGE_NAME}.hash"
  "buildroot-external/patches/${PACKAGE_NAME}-headers/${PACKAGE_NAME}-headers.hash")
CURRENT_VERSION=$(lite_config_value "${VAR}" "${CONFIGS[@]}")

# extract sha256 checksum
if ! wget --passive-ftp -nd -t 3 --spider "${CHECKSUM_URL}"; then
  echo "Failed to download checksum list for ${PACKAGE_NAME}" >&2
  exit 1
fi
CHECKSUM_CONTENT=$(wget --passive-ftp -nd -t 3 -O - "${CHECKSUM_URL}")
ID=${1:-$(echo "${CHECKSUM_CONTENT}" | grep -oE "${PACKAGE_NAME}-6\.18\.[0-9]+\.tar\.xz" | sed -E "s/^${PACKAGE_NAME}-//; s/\.tar\.xz$//" | sort -V | tail -n1)}
if [[ -z "${ID}" ]]; then
  echo "Failed to resolve latest ${PACKAGE_NAME} 6.18.x version from ${CHECKSUM_URL}" >&2
  exit 1
fi
ARCHIVE="${PACKAGE_NAME}-${ID}.tar.xz"
ARCHIVE_HASH=$(echo "${CHECKSUM_CONTENT}" | awk -v n="${ARCHIVE}" '$2 == n { print $1 }')
if [[ -z "${ARCHIVE_HASH}" ]]; then
  echo "no hash found for ${ARCHIVE}" >&2
  exit 1
fi
# and our own download of the archive must hash as kernel.org says
lite_archive_sha256 "${PROJECT_URL}/${ARCHIVE}" "${ARCHIVE_HASH}" >/dev/null

# hash files first: a refusal there leaves the configs as they were
for h in "${HASH_FILES[@]}"; do
  lite_hash_set "${h}" "${ARCHIVE_HASH}" "${ARCHIVE}"
done
sed -i "s|^${VAR}=\".*\"$|${VAR}=\"${ID}\"|" "${CONFIGS[@]}"
if [[ "${CURRENT_VERSION}" != "${ID}" ]]; then
  for h in "${HASH_FILES[@]}"; do
    lite_hash_drop_unused "${h}" "${PACKAGE_NAME}-${CURRENT_VERSION}.tar.xz" "${VAR}=\"${CURRENT_VERSION}\""
  done
fi
echo "${PACKAGE_NAME}: ${CURRENT_VERSION} -> ${ID} (${ARCHIVE_HASH})"
