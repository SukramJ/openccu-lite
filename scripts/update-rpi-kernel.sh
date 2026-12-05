#!/bin/bash
# shellcheck source=/dev/null
# openccu-lite: pins the Raspberry Pi kernel of lite's Pi products (aarch64-rpi3, aarch64-rpi4) -
# a stable_YYYYMMDD tag of raspberrypi/linux (the newest without an argument) or a commit given as
# the argument - and writes the archive's hash (two downloads that agree) into linux.hash and
# linux-headers.hash. Upstream's configs are left to upstream's merges.
# Usage: scripts/update-rpi-kernel.sh [<tag or commit>]
set -e
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/utils/utils.sh"
source "${SCRIPT_DIR}/utils/lite-pin.sh"

CONFIGS=(buildroot-external/configs/aarch64-rpi3.config buildroot-external/configs/aarch64-rpi4.config)
PACKAGE_NAME="linux"
PROJECT_URL="https://github.com/raspberrypi/linux"
VAR=BR2_LINUX_KERNEL_CUSTOM_TARBALL_LOCATION
HASH_FILES=("buildroot-external/patches/${PACKAGE_NAME}/${PACKAGE_NAME}.hash"
  "buildroot-external/patches/${PACKAGE_NAME}-headers/${PACKAGE_NAME}-headers.hash")

CURRENT_URL=$(lite_config_value "${VAR}" "${CONFIGS[@]}")
CURRENT_ID=$(sed -nE "s|^${PROJECT_URL}/archive/([^/\"]+)\.tar\.gz$|\1|p" <<<"${CURRENT_URL}")
if [[ -z "${CURRENT_ID}" ]]; then
  echo "${VAR} is not a ${PROJECT_URL} archive: ${CURRENT_URL}" >&2
  exit 1
fi

if [[ -z "${1}" && "${CURRENT_ID}" =~ ^[0-9a-f]{40}$ ]]; then
  # the newest stable_ tag can be older than a commit pin; the upstream versions report says which
  echo "rpi-kernel is pinned to the commit ${CURRENT_ID}: pass the stable_ tag or commit to move to" >&2
  exit 1
fi
ID=${1:-$(resolve_latest_github_stable_tag "raspberrypi" "linux" '^stable_[0-9]+$')}
if [[ -z "${1}" ]]; then
  exit_if_version_unchanged "${CURRENT_ID}" "${ID}" "rpi-kernel"
fi
ARCHIVE="${ID}.tar.gz"
# the URL the configs name, so the hash is the one buildroot checks
ARCHIVE_URL="${PROJECT_URL}/archive/${ARCHIVE}"

# the archive's hash from two downloads that must agree
ARCHIVE_HASH=$(lite_archive_sha256 "${ARCHIVE_URL}")

# hash files first: a refusal there leaves the configs as they were
for h in "${HASH_FILES[@]}"; do
  lite_hash_set "${h}" "${ARCHIVE_HASH}" "${ARCHIVE}"
done
sed -i "s|^${VAR}=\".*\"$|${VAR}=\"${ARCHIVE_URL}\"|" "${CONFIGS[@]}"
if [[ "${CURRENT_ID}" != "${ID}" ]]; then
  for h in "${HASH_FILES[@]}"; do
    lite_hash_drop_unused "${h}" "${CURRENT_ID}.tar.gz" "/archive/${CURRENT_ID}.tar.gz\""
  done
fi
echo "rpi-kernel: ${CURRENT_ID} -> ${ID} (${ARCHIVE_HASH})"
