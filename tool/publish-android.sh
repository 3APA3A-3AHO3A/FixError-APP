#!/usr/bin/env bash
# Публикация APK в релиз FixError-releases вместе с update.json, по которому
# приложение узнаёт о новой версии (lib/src/update.dart).
#   tool/publish-android.sh <тег> <префикс файлов> <stable|test> <версия> <заметки>
# Запускать в папке с app-<abi>-release.apk. Нужны GH_TOKEN и GH_REPO.
set -euo pipefail
tag=$1 prefix=$2 channel=$3 version=$4 notes=$5
build=${GITHUB_RUN_NUMBER:?}

declare -A short=([arm64-v8a]=arm64 [armeabi-v7a]=armv7 [x86_64]=x86_64)
apks=()
json='{}'
for abi in arm64-v8a armeabi-v7a x86_64; do
  name="$prefix-${short[$abi]}.apk"
  mv "app-$abi-release.apk" "$name"
  apks+=("$name")
  sha=$(sha256sum "$name" | cut -d' ' -f1)
  size=$(stat -c %s "$name")
  json=$(jq --arg abi "$abi" --arg name "$name" --arg sha "$sha" --argjson size "$size" \
    '.[$abi] = {name: $name, sha256: $sha, size: $size}' <<<"$json")
done
# Универсальный APK — для ручной установки; приложение берёт файл своей архитектуры.
mv app-release.apk "$prefix.apk"
apks+=("$prefix.apk")
jq -n --argjson build "$build" --arg version "$version" --arg tag "$tag" \
  --arg channel "$channel" --arg notes "$notes" --argjson apks "$json" \
  '{build: $build, version: $version, tag: $tag, channel: $channel, notes: $notes, apks: $apks}' > update.json
cat update.json

if gh release view "$tag" >/dev/null 2>&1; then
  # Сначала APK, потом update.json: приложение не увидит сборку раньше файлов.
  gh release upload "$tag" "${apks[@]}" --clobber
  gh release upload "$tag" update.json --clobber
  gh release edit "$tag" --notes "$notes"
else
  args=()
  if [ "$channel" = test ]; then
    args+=(--prerelease --title "Тестовая сборка Android")
  else
    args+=(--latest --title "FixError $version")
  fi
  # Тег создаётся в репозитории релизов на main. --target обязателен: в
  # рабочей копии приложения тот же тег уже есть (сборка по тегу vX.Y.Z), и
  # без него gh требует сначала отправить этот тег в репозиторий релизов.
  gh release create "$tag" "${apks[@]}" update.json "${args[@]}" --target main --notes "$notes"
fi
