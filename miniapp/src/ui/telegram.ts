/** То немногое из Telegram.WebApp, чем пользуется приложение. */
interface WebApp {
  initData: string;
  initDataUnsafe: { user?: { first_name?: string; allows_write_to_pm?: boolean } };
  isVersionAtLeast(version: string): boolean;
  ready(): void;
  expand(): void;
  setHeaderColor(color: string): void;
  setBackgroundColor(color: string): void;
  setBottomBarColor(color: string): void;
  disableVerticalSwipes(): void;
  requestWriteAccess(callback?: (allowed: boolean) => void): void;
  openLink(url: string): void;
  addToHomeScreen(): void;
  BackButton: { show(): void; hide(): void; onClick(f: () => void): void; offClick(f: () => void): void };
  HapticFeedback: {
    impactOccurred(style: "light" | "medium" | "heavy"): void;
    selectionChanged(): void;
  };
}

/** null в обычном браузере: скрипт Telegram есть, а подписи нет. */
export function webApp(): WebApp | null {
  if (typeof window === "undefined") return null;
  const app = (window as { Telegram?: { WebApp?: WebApp } }).Telegram?.WebApp;
  return app?.initData ? app : null;
}

export function startWebApp() {
  const app = webApp();
  if (!app) return;
  app.ready();
  app.expand();
  if (app.isVersionAtLeast("6.1")) {
    app.setHeaderColor("#000000");
    app.setBackgroundColor("#000000");
  }
  if (app.isVersionAtLeast("7.7")) app.disableVerticalSwipes();
  if (app.isVersionAtLeast("7.10")) app.setBottomBarColor("#000000");
}

export function haptic(kind: "tap" | "done" | "event") {
  const app = webApp();
  if (!app?.isVersionAtLeast("6.1")) return;
  if (kind === "tap") app.HapticFeedback.selectionChanged();
  else app.HapticFeedback.impactOccurred(kind === "done" ? "medium" : "heavy");
}

export function openUrl(url: string) {
  const app = webApp();
  if (app) app.openLink(url);
  else window.open(url, "_blank", "noopener");
}

/** Бот может писать первым только с разрешения. */
export function askToWrite(): Promise<boolean> {
  const app = webApp();
  if (!app || app.initDataUnsafe.user?.allows_write_to_pm || !app.isVersionAtLeast("6.9")) return Promise.resolve(true);
  return new Promise((resolve) => app.requestWriteAccess(resolve));
}
