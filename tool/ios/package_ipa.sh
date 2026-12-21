#!/usr/bin/env bash
# Упаковывает собранный Runner.app в неподписанный IPA.
#   package_ipa.sh <Runner.app> <файл.ipa>
# ENABLE_WIDGET / ENABLE_HEALTH = true добавляют права App Group и HealthKit.
set -euo pipefail

app=$1
ipa=$2
expected_id=com.almas.system
app_group=group.com.almas.system
widget=${ENABLE_WIDGET:-false}
health=${ENABLE_HEALTH:-false}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fail() {
  echo "::error::$1"
  exit 1
}

# Другой bundle id — это другое приложение: обновление встало бы рядом, с
# пустой базой. Такую сборку выпускать нельзя.
bundle_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
[ "$bundle_id" = "$expected_id" ] || fail "bundle id $bundle_id вместо $expected_id"

appex=$app/PlugIns/SistemaWidgetExtension.appex
if [ "$widget" = true ]; then
  [ -d "$appex" ] || fail 'виджет включён, но расширения нет в сборке'
elif [ -d "$app/PlugIns" ]; then
  fail 'виджет выключен, но в сборке есть расширение'
fi

entitlements() { # <файл> <нужен ли HealthKit>
  /usr/libexec/PlistBuddy -c 'Clear dict' "$1" >/dev/null
  if [ "$widget" = true ]; then
    /usr/libexec/PlistBuddy \
      -c 'Add :com.apple.security.application-groups array' \
      -c "Add :com.apple.security.application-groups:0 string $app_group" "$1"
  fi
  if [ "$2" = true ]; then
    /usr/libexec/PlistBuddy -c 'Add :com.apple.developer.healthkit bool true' "$1"
  fi
}

check() { # <что> <право>
  local signed
  signed=$(codesign -d --entitlements - --xml "$1" 2>/dev/null)
  [[ $signed == *"$2"* ]] || fail "в подписи $(basename "$1") нет права $2"
}

# --no-codesign выбрасывает права, а SideStore узнаёт о них из подписи
# исполняемого файла. Поэтому ставим временную подпись без сертификата:
# SideStore заменит её своей, но список прав прочитает.
if [ "$widget" = true ] || [ "$health" = true ]; then
  if [ -d "$app/Frameworks" ]; then
    find "$app/Frameworks" -maxdepth 1 \( -name '*.framework' -o -name '*.dylib' \) \
      -exec codesign --force --sign - {} +
  fi
  if [ "$widget" = true ]; then
    entitlements "$work/widget.plist" false
    codesign --force --sign - --entitlements "$work/widget.plist" "$appex"
    check "$appex" com.apple.security.application-groups
  fi
  entitlements "$work/app.plist" "$health"
  codesign --force --sign - --entitlements "$work/app.plist" "$app"
  if [ "$widget" = true ]; then check "$app" com.apple.security.application-groups; fi
  if [ "$health" = true ]; then check "$app" com.apple.developer.healthkit; fi
fi

mkdir -p "$work/Payload" "$(dirname "$ipa")"
cp -R "$app" "$work/Payload/Runner.app"
rm -f "$ipa"
target=$(cd "$(dirname "$ipa")" && pwd)/$(basename "$ipa")
(cd "$work" && zip -qry -9 "$target" Payload)
echo "Готово: $(basename "$ipa"), $(du -h "$ipa" | cut -f1)"
