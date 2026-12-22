/** Ошибка, текст которой можно показать пользователю. */
export class UserError extends Error {}

/** Сервер настроен неверно. Текст говорит владельцу, что исправить. */
export class ConfigError extends Error {}
