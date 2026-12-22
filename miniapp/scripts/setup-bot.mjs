// Привязывает бота к развёрнутому приложению. Повторный запуск безопасен.
const { TELEGRAM_BOT_TOKEN: token, TELEGRAM_WEBHOOK_SECRET: secret, APP_URL: url } = process.env;
if (!token || !secret || !url?.startsWith("https://")) {
  console.error("Заполни в .env.local: TELEGRAM_BOT_TOKEN, TELEGRAM_WEBHOOK_SECRET и APP_URL (https://…).");
  process.exit(1);
}

const calls = [
  ["setWebhook", {
    url: `${url}/api/telegram`,
    secret_token: secret,
    allowed_updates: ["message", "callback_query"],
    drop_pending_updates: true,
  }],
  ["setChatMenuButton", { menu_button: { type: "web_app", text: "Система", web_app: { url } } }],
  ["setMyCommands", {
    commands: [
      { command: "today", description: "Квесты на сегодня" },
      { command: "backup", description: "Прислать резервную копию" },
      { command: "id", description: "Мой Telegram ID" },
    ],
  }],
];
for (const [method, body] of calls) {
  const response = await fetch(`https://api.telegram.org/bot${token}/${method}`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify(body),
  });
  const { ok, description } = await response.json();
  console.log(`${ok ? "готово" : "ошибка"}: ${method}${ok ? "" : ` (${description})`}`);
  if (!ok) process.exitCode = 1;
}
