#!/bin/bash

set -euo pipefail

VERSIE=1.47.0
SHA256=144af53f2bbd921cef6f8bea88bb9faddca865da3fbc657cc9b4d2001097d5db
URL="https://mirrors.edge.kernel.org/pub/linux/kernel/people/tytso/e2fsprogs/v$VERSIE/e2fsprogs-$VERSIE.tar.xz"
PROJ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOEL="$PROJ/container/herstel"
TOOLS="e2fsck/e2fsck misc/tune2fs misc/mke2fs resize/resize2fs"
CONF="--disable-nls --disable-shared --disable-fuse2fs"

WERK="$(mktemp -d)"; trap 'rm -rf "$WERK"' EXIT
echo "== e2fsprogs $VERSIE downloaden"
curl -sSfL -o "$WERK/src.tar.xz" "$URL"
if command -v sha256sum >/dev/null; then GOT=$(sha256sum "$WERK/src.tar.xz" | cut -d' ' -f1)
else GOT=$(shasum -a 256 "$WERK/src.tar.xz" | cut -d' ' -f1); fi
[ "$GOT" = "$SHA256" ] || { echo "STOP: checksum klopt niet ($GOT)"; exit 1; }
tar -C "$WERK" -xJf "$WERK/src.tar.xz"

BOUW='set -e; cd /werk/e2fsprogs-'"$VERSIE"'
./configure '"$CONF"' $HOSTARG LDFLAGS=-static "CFLAGS=-Os -static -std=gnu11 -w -fcommon" >/dev/null
make -j"$(nproc)" libs >/dev/null
for t in '"$TOOLS"'; do make -C "$(dirname $t)" "$(basename $t)" >/dev/null; done
mkdir -p /werk/uit; for t in '"$TOOLS"'; do cp "$t" /werk/uit/; $STRIP /werk/uit/$(basename $t); done'

if [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = aarch64 ]; then
  echo "== bouwen (aarch64-Linux, direct)"
  ( cd "$WERK" && HOSTARG= STRIP=strip bash -c "${BOUW//\/werk/$WERK}" )
elif CT=$(command -v docker || command -v podman); then
  echo "== bouwen (arm64-container via $(basename "$CT"))"
  "$CT" run --rm --platform linux/arm64 -v "$WERK:/werk" debian:bookworm bash -c \
    "apt-get update -qq >/dev/null && apt-get install -y -qq build-essential pkg-config >/dev/null && HOSTARG= STRIP=strip bash -c '$BOUW'"
elif command -v aarch64-linux-gnu-gcc >/dev/null; then
  echo "== bouwen (cross-compiler aarch64-linux-gnu-gcc)"
  ( cd "$WERK" && CC=aarch64-linux-gnu-gcc HOSTARG=--host=aarch64-linux-gnu STRIP=aarch64-linux-gnu-strip \
      bash -c "${BOUW//\/werk/$WERK}" )
else
  echo "STOP: geen bouwomgeving. Nodig: aarch64-Linux, docker/podman, of aarch64-linux-gnu-gcc."; exit 1
fi

for t in $TOOLS; do
  b=$(basename "$t")
  file "$WERK/uit/$b" | grep -q 'ARM aarch64.*statically linked' || { echo "STOP: $b is geen statische aarch64-binary"; exit 1; }
  install -m 755 "$WERK/uit/$b" "$DOEL/$b"
  echo "   ok  container/herstel/$b ($(wc -c <"$DOEL/$b" | tr -d ' ') B)"
done
echo "== klaar"
