#!/bin/bash
# openccu-lite: helpers for the bump scripts that pin a component in lite's product configs
# (update-rpi-kernel.sh, update-rpi-firmware.sh, update-kernel-upstream.sh). Sourced, not run.
#
# The hash files under buildroot-external/patches are shared by lite's configs and upstream's
# (which the fork carries but does not build), so a bump adds the new archive's line and drops the
# old one only when no config names it any more; a line already there is left where it is.
#
# The archive's hash is never taken from one download (task 563, as the piVCCU updaters do): two
# downloads must hash the same, or one download must hash as the vendor's published sum.

# lite_config_value <variable> <config>...: the one value the configs give the variable; exit 1
# when they disagree or one lacks it
function lite_config_value() {
  local var=${1}
  shift
  local values
  values=$(for c in "$@"; do
    sed -nE "s|^${var}=\"([^\"]*)\"$|\1|p" "${c}" | head -n1 | grep . || echo "<missing in ${c}>"
  done | sort -u)
  if [[ $(printf '%s\n' "${values}" | wc -l) -ne 1 || "${values}" == "<missing"* ]]; then
    echo "${var} differs across $* (${values//$'\n'/, }), refusing to update" >&2
    return 1
  fi
  printf '%s\n' "${values}"
}

# lite_hash_set <hash file> <sha256> <file name>: the file's line is there with this hash; a line
# with another hash for the same name is refused (the archive changed under its name)
function lite_hash_set() {
  local file=${1} sum=${2} name=${3}
  local have
  have=$(awk -v n="${name}" '$1 == "sha256" && $3 == n { print $2 }' "${file}")
  if [[ -z "${have}" ]]; then
    echo "sha256  ${sum}  ${name}" >>"${file}"
  elif [[ "${have}" != "${sum}" ]]; then
    echo "${file} has ${name} with sha256 ${have}, the download is ${sum}: refusing to change it" >&2
    return 1
  fi
}

# lite_hash_drop_unused <hash file> <file name> <text>: drop the file's line unless a product
# config under buildroot-external/configs still contains <text>
function lite_hash_drop_unused() {
  local file=${1} name=${2} text=${3}
  if grep -rqF -- "${text}" buildroot-external/configs; then
    return 0
  fi
  awk -v n="${name}" '!($1 == "sha256" && $3 == n)' "${file}" >"${file}.new" && mv "${file}.new" "${file}"
}

# lite_archive_sha256 <url> [<published sha256>]: print the archive's sha256. Without a published
# sum the archive is downloaded twice and the two must hash the same; with one (kernel.org's
# sha256sums.asc) one download must hash to it. Exit 1 on a failed or empty download or a mismatch.
# The download is streamed into sha256sum, nothing is kept on disk.
function lite_archive_sha256() {
  local url=${1} published=${2:-}
  local empty=e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
  local sums=() s n=2
  [[ -n "${published}" ]] && n=1
  while [[ ${#sums[@]} -lt ${n} ]]; do
    if ! s=$(set -o pipefail; wget --passive-ftp -nd -t 3 -O - "${url}" | sha256sum | awk '{ print $1 }') ||
      [[ ! "${s}" =~ ^[0-9a-f]{64}$ || "${s}" == "${empty}" ]]; then
      echo "downloading ${url} failed (download $((${#sums[@]} + 1)) of ${n})" >&2
      return 1
    fi
    sums+=("${s}")
  done
  if [[ -n "${published}" ]]; then
    if [[ "${sums[0]}" != "${published}" ]]; then
      echo "${url} hashes ${sums[0]}, the published sum is ${published}: refusing to pin it" >&2
      return 1
    fi
  elif [[ "${sums[0]}" != "${sums[1]}" ]]; then
    echo "two downloads of ${url} differ (${sums[0]}, ${sums[1]}): no stable archive, no hash" >&2
    return 1
  fi
  printf '%s\n' "${sums[0]}"
}
