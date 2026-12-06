#!/bin/sh
# openccu-lite: every package patch of the lite products applies to the package version the product
# builds. Runs upstream's check-patches.sh (OpenCCU #4850) through `make PRODUCT=<p> check-patches`
# for each product: downloads, extracts and patches the packages that have patches in one of the
# product's BR2_GLOBAL_PATCH_DIR directories, compiles nothing. A buildroot version bump that a patch
# no longer fits fails here, not hours into an image build.
#
# The check dircleans the packages it patches, so it refuses a build tree that holds images (a warm
# tree on the build host would lose its kernel and U-Boot builds). After a version bump in a product
# config, remove build-<product>/.config first: the Makefile does not regenerate an existing one.
#
# Usage: sh scripts/lite-check-patches.sh [<product> ...]    (from the fork's checkout; default: the
#        lite products x86_64-ova aarch64-rpi4 aarch64-rpi3; BR2_DL_DIR is passed on to buildroot)
set -u
cd "$(dirname "$0")/.." || exit 2
products=${*:-x86_64-ova aarch64-rpi4 aarch64-rpi3}
fails=0
for p in $products; do
  if [ ! -f "buildroot-external/configs/$p.config" ]; then
    echo "FAIL $p: no buildroot-external/configs/$p.config"; fails=$((fails+1)); continue
  fi
  if [ -d "build-$p/images" ]; then
    echo "FAIL $p: build-$p holds a build (images/); the check would dirclean its packages - run it in a clean checkout"
    fails=$((fails+1)); continue
  fi
  if make PRODUCT="$p" ${BR2_DL_DIR:+BR2_DL_DIR="$BR2_DL_DIR"} check-patches; then
    echo "ok   $p: every package patch applies"
  else
    echo "FAIL $p: a package patch does not apply (the log above names it)"; fails=$((fails+1))
  fi
done
echo; [ "$fails" -eq 0 ] && { echo "lite-check-patches: all passed"; exit 0; }
echo "lite-check-patches: $fails product(s) failed"; exit 1
