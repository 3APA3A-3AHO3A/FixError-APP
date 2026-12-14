#!/usr/bin/env bash
# Скачивает ядро из релиза FixError-releases и кладёт его в jniLibs как
# libprizrak.so. Проверяет контрольные суммы из релиза и, если есть,
# закреплённые в tool/core.sha256.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck disable=SC1091
source <(grep -E '^[A-Z_]+=' "$root/tool/core.env")
base="https://github.com/3APA3A-3AHO3A/FixError-releases/releases/download/${CORE_RELEASE}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

curl -fsSL --retry 3 -o "$tmp/SHA256SUMS" "$base/SHA256SUMS"
declare -A abi=(
  [arm64-v8a]=prizrak-core-android-arm64
  [armeabi-v7a]=prizrak-core-android-armv7
  [x86_64]=prizrak-core-android-x86_64
)
for a in "${!abi[@]}"; do
  f="${abi[$a]}"
  curl -fsSL --retry 3 -o "$tmp/$f" "$base/$f"
  (cd "$tmp" && grep " $f\$" SHA256SUMS | sha256sum -c --quiet -)
  if [ -f "$root/tool/core.sha256" ]; then
    (cd "$tmp" && grep " $f\$" "$root/tool/core.sha256" | sha256sum -c --quiet -)
  fi
  mkdir -p "$root/android/app/src/main/jniLibs/$a"
  install -m 0755 "$tmp/$f" "$root/android/app/src/main/jniLibs/$a/libprizrak.so"
  echo "$a: $f"
done
