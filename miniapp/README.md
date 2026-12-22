# Система: Telegram Mini App

Next.js-версия трекера. Открывается из чата с ботом, напоминания приходят сообщениями. Доступ только у одного аккаунта.

Запуск с нуля: [docs/SETUP.md](docs/SETUP.md). Дизайн: [../DESIGN.md](../DESIGN.md).

## Разработка

```bash
npm install
cp .env.example .env.local   # раскомментируй DEV_WITHOUT_TELEGRAM=1
npm run dev
npm run typecheck && npm run lint && npm test && npm run build
```

`DEV_WITHOUT_TELEGRAM=1` отключает проверку владельца и действует только в `npm run dev`. Не открывай этот порт наружу.

## Устройство

```
src/domain/  правила игры без ввода-вывода: общие для клиента и сервера
src/server/  база, действия, бот, уведомления, копии
src/ui/      экраны
src/app/     страница и API: action, telegram, cron, health
```

- XP, уровень, стрик и штрафы не хранятся: `replay()` считает их из записей.
- Любое изменение идёт через `POST /api/action` и схему `actionSchema`. В ответ приходит полный срез данных.
- Новая миграция: увеличь `SCHEMA_VERSION` и допиши `MIGRATIONS` в `src/server/schema.ts`. Перед ней копия сохраняется сама.
