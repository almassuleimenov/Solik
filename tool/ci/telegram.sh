#!/usr/bin/env bash
# Отправляет IPA в Telegram. Файлы больше лимита Bot API уходят ссылкой.
#   telegram.sh <файл.ipa> <версия> <сборка> <файл changelog> <ссылка на релиз>
# Журнал публичный: ответы Telegram содержат имя чата, поэтому не печатаются.
set -euo pipefail

ipa=$1 version=$2 build=$3 changelog=$4 release=$5

if [ -z "${TELEGRAM_BOT_TOKEN:-}" ] || [ -z "${TELEGRAM_CHAT_ID:-}" ]; then
  echo '::warning::Секреты Telegram не заданы, отправка пропущена. IPA лежит в релизе.'
  exit 0
fi

limit=$((49 * 1000 * 1000)) # лимит 50 МБ, запас на поля запроса
size=$(wc -c <"$ipa" | tr -d ' ')
# Подпись к файлу не длиннее 1024 символов.
text=$(printf 'Система %s, сборка %s\n\n%s' "$version" "$build" "$(cat "$changelog")" |
  python3 -c 'import sys; print(sys.stdin.read()[:900])')

if [ "$size" -le "$limit" ]; then
  args=(sendDocument --form-string "caption=$text" -F "document=@$ipa")
else
  args=(sendMessage --form-string "text=$text

Файл больше 50 МБ, скачай его из релиза: $release")
fi

# Адрес с токеном передаём через stdin, чтобы его не было в списке процессов.
if ! response=$(printf 'url = "https://api.telegram.org/bot%s/%s"\n' "$TELEGRAM_BOT_TOKEN" "${args[0]}" |
  curl -sS --max-time 300 --retry 3 --config - \
    --form-string "chat_id=$TELEGRAM_CHAT_ID" "${args[@]:1}"); then
  echo '::error::Telegram недоступен. IPA лежит в релизе.'
  exit 1
fi
if [ "$(jq -r .ok <<<"$response")" != true ]; then
  echo "::error::Telegram отказал: $(jq -r '.description // "без описания"' <<<"$response")"
  exit 1
fi
echo 'Отправлено в Telegram'
