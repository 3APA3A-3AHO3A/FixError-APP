#!/usr/bin/env bash
# Публикация сборки Windows в релиз FixError-releases вместе с
# update-windows.json, по которому приложение узнаёт о новой версии
# (lib/src/update.dart).
#   tool/publish-windows.sh <тег> <префикс файлов> <stable|test> <версия> <заметки>
# Запускать в папке с FixError-Setup.exe и FixError-portable.zip. Нужны GH_TOKEN и GH_REPO.
set -euo pipefail
tag=$1 prefix=$2 channel=$3 version=$4 notes=$5
build=${GITHUB_RUN_NUMBER:?}

setup="$prefix-Setup.exe"
portable="$prefix-portable.zip"
# Префикс «FixError» даёт те же имена: mv a a завершается ошибкой, поэтому только при отличии.
[ "$setup" = FixError-Setup.exe ] || mv FixError-Setup.exe "$setup"
[ "$portable" = FixError-portable.zip ] || mv FixError-portable.zip "$portable"
sha=$(sha256sum "$setup" | cut -d' ' -f1)
size=$(stat -c %s "$setup")
# Тот же формат, что у update.json Android: ключ — платформа, файл — установщик.
jq -n --argjson build "$build" --arg version "$version" --arg tag "$tag" \
  --arg channel "$channel" --arg notes "$notes" \
  --arg name "$setup" --arg sha "$sha" --argjson size "$size" \
  '{build: $build, version: $version, tag: $tag, channel: $channel, notes: $notes,
    apks: {"windows-x64": {name: $name, sha256: $sha, size: $size}}}' > update-windows.json
cat update-windows.json

if gh release view "$tag" >/dev/null 2>&1; then
  # Сначала файлы, потом update-windows.json: приложение не увидит сборку раньше файлов.
  gh release upload "$tag" "$setup" "$portable" --clobber
  gh release upload "$tag" update-windows.json --clobber
  if [ "$channel" = test ]; then
    gh release edit "$tag" --notes "$notes"
  fi
else
  args=()
  if [ "$channel" = test ]; then
    args+=(--prerelease --title "Тестовая сборка Windows")
  else
    args+=(--latest --title "FixError $version")
  fi
  gh release create "$tag" "$setup" "$portable" update-windows.json "${args[@]}" --notes "$notes"
fi
