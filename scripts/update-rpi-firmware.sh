#!/bin/bash
# shellcheck source=/dev/null
# openccu-lite: pins the Raspberry Pi firmware of lite's Pi products (aarch64-rpi3, aarch64-rpi4)
# and writes the archive's hash (two downloads that agree) into rpi-firmware.hash. The firmware
# belongs to the kernel: pass the raspberrypi/firmware commit whose extra/git_hash is the kernel's
# (or upstream's pair); without an argument it takes the newest of the current pin's kind (master's
# head for a commit). Upstream's configs are left to upstream's merges.
# Usage: scripts/update-rpi-firmware.sh [<commit or release>]
set -e
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/utils/utils.sh"
source "${SCRIPT_DIR}/utils/lite-pin.sh"

CONFIGS=(buildroot-external/configs/aarch64-rpi3.config buildroot-external/configs/aarch64-rpi4.config)
PACKAGE_NAME="rpi-firmware"
PROJECT_URL="https://github.com/raspberrypi/firmware"
VAR=BR2_PACKAGE_RPI_FIRMWARE_VERSION
HASH_FILE="buildroot-external/patches/${PACKAGE_NAME}/${PACKAGE_NAME}.hash"
CURRENT_ID=$(lite_config_value "${VAR}" "${CONFIGS[@]}")

function pin_type() {
  local id="${1}"
  if [[ "${id}" =~ ^[0-9a-f]{40}$ ]]; then
    echo "commit"
    return
  fi
  if [[ "${id}" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
    echo "release"
    return
  fi
  echo "unknown"
}

CURRENT_PIN_TYPE=$(pin_type "${CURRENT_ID}")
if [[ "${CURRENT_PIN_TYPE}" == "unknown" ]]; then
  echo "Unsupported ${PACKAGE_NAME} pin format '${CURRENT_ID}'. Expected release version or 40-char commit SHA." >&2
  exit 1
fi

if [[ -n "${1}" ]]; then
  ID=${1}
  if [[ $(pin_type "${ID}") == "unknown" ]]; then
    echo "Unsupported ${PACKAGE_NAME} pin format '${ID}'. Expected release version or 40-char commit SHA." >&2
    exit 1
  fi
else
  if [[ "${CURRENT_PIN_TYPE}" == "commit" ]]; then
    ID=$(resolve_latest_github_head_commit "raspberrypi" "firmware")
  else
    ID=$(resolve_latest_github_stable_tag "raspberrypi" "firmware" '^[0-9]+(\.[0-9]+)*$')
  fi

  RESOLVED_PIN_TYPE=$(pin_type "${ID}")
  if [[ "${RESOLVED_PIN_TYPE}" != "${CURRENT_PIN_TYPE}" ]]; then
    echo "Refusing to switch ${PACKAGE_NAME} pin type automatically (${CURRENT_PIN_TYPE} -> ${RESOLVED_PIN_TYPE}). Use an explicit script argument to override." >&2
    exit 1
  fi
  exit_if_version_unchanged "${CURRENT_ID}" "${ID}" "${PACKAGE_NAME}"
fi

ARCHIVE="${PACKAGE_NAME}-${ID}.tar.gz"
# github's archive of the ref, under the name buildroot's rpi-firmware package gives it
ARCHIVE_URL="${PROJECT_URL}/archive/${ID}/${ARCHIVE}"

# the archive's hash from two downloads that must agree
ARCHIVE_HASH=$(lite_archive_sha256 "${ARCHIVE_URL}")

# the hash file first: a refusal there leaves the configs as they were
lite_hash_set "${HASH_FILE}" "${ARCHIVE_HASH}" "${ARCHIVE}"
sed -i "s|^${VAR}=\".*\"$|${VAR}=\"${ID}\"|" "${CONFIGS[@]}"
if [[ "${CURRENT_ID}" != "${ID}" ]]; then
  lite_hash_drop_unused "${HASH_FILE}" "${PACKAGE_NAME}-${CURRENT_ID}.tar.gz" "${VAR}=\"${CURRENT_ID}\""
fi
echo "${PACKAGE_NAME}: ${CURRENT_ID} -> ${ID} (${ARCHIVE_HASH})"
