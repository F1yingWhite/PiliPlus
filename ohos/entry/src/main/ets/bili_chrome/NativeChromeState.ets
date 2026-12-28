import { deviceInfo } from '@kit.BasicServicesKit';

/**
 * Shared AppStorage keys, tokens, and callback bridge for the native HarmonyOS 7
 * HDS chrome overlay layered directly over `FlutterPage` (zero HCPP, zero PlatformView).
 */
export const CHROME_KEY_VISIBLE: string = 'biliChrome_visible';
export const CHROME_KEY_ACTIVE_SHELL_TAB: string = 'biliChrome_activeShellTab';
export const CHROME_KEY_SHOW_HOME_HEADER: string = 'biliChrome_showHomeHeader';
export const CHROME_KEY_SHOW_SUB_TABS: string = 'biliChrome_showSubTabs';
export const CHROME_KEY_SHOW_TOP_BLUR: string = 'biliChrome_showTopBlur';
export const CHROME_KEY_SHOW_DOCK: string = 'biliChrome_showDock';
export const CHROME_KEY_DOCK_HIDE_FRACTION: string = 'biliChrome_dockHideFraction';
export const CHROME_KEY_HEADER_FADE: string = 'biliChrome_headerFade';
export const CHROME_KEY_SINK_PROGRESS: string = 'biliChrome_sinkProgress';
export const CHROME_KEY_IS_DARK: string = 'biliChrome_isDark';
export const CHROME_KEY_ACCENT_COLOR: string = 'biliChrome_accentColor';
export const CHROME_KEY_GLASS_ENABLED: string = 'biliChrome_glassEnabled';
export const CHROME_KEY_REDUCE_MOTION: string = 'biliChrome_reduceMotion';
export const CHROME_KEY_IS_LEFT_HANDED: string = 'biliChrome_isLeftHanded';
export const CHROME_KEY_SEARCH_HINT: string = 'biliChrome_searchHint';
export const CHROME_KEY_AVATAR_URL: string = 'biliChrome_avatarUrl';
export const CHROME_KEY_IS_LOGIN: string = 'biliChrome_isLogin';
export const CHROME_KEY_IS_ANONYMOUS: string = 'biliChrome_isAnonymous';
export const CHROME_KEY_UNREAD_COUNT: string = 'biliChrome_unreadCount';
export const CHROME_KEY_HOME_TABS_JSON: string = 'biliChrome_homeTabsJson';
export const CHROME_KEY_HOME_TAB_INDEX: string = 'biliChrome_homeTabIndex';
export const CHROME_KEY_HOME_TAB_POSITION: string = 'biliChrome_homeTabPosition';
export const CHROME_KEY_DOCK_ITEMS_JSON: string = 'biliChrome_dockItemsJson';
export const CHROME_KEY_STATUS_BAR_INSET: string = 'biliChrome_statusBarInset';
export const CHROME_KEY_BOTTOM_INSET: string = 'biliChrome_bottomInset';

export interface DockItemSpec {
  key: string;
  label: string;
  badgeCount: number;
}

export const DEFAULT_HOME_TABS_JSON: string = '["直播","推荐","热门","分区","番剧","影视"]';
export const DEFAULT_DOCK_ITEMS_JSON: string =
  '[{"key":"home","label":"首页","badgeCount":0},{"key":"dynamics","label":"动态","badgeCount":0},{"key":"mine","label":"我的","badgeCount":0}]';

let cachedImmersiveSupport: boolean | null = null;

/** Matches `AppTheme.isImmersiveUiSupported()` in `biliharmony@5a045bc` (API 26+). */
export function isImmersiveUiSupported(): boolean {
  if (cachedImmersiveSupport !== null) {
    return cachedImmersiveSupport;
  }
  try {
    cachedImmersiveSupport = deviceInfo.apiAvailable('26.0.0');
  } catch (_) {
    cachedImmersiveSupport = false;
  }
  return cachedImmersiveSupport;
}

/** ArkUI 8-digit hex color helper (`#AARRGGBB`, alpha first). */
export function chromeColorWithAlpha(color: string, alpha: string): string {
  const raw: string = color.startsWith('#') ? color.substring(1) : color;
  const rgb: string = raw.length >= 6 ? raw.substring(raw.length - 6) : 'FB7299';
  return '#' + alpha + rgb;
}

/** Exact surface & shadow tokens ported from `biliharmony@5a045bc` `SurfaceTokens.ets`. */
export class ChromeSurfaceTokens {
  static readonly danger: string = '#FB4A4A';
  static readonly radiusPill: number = 999;
  static readonly dockBarHeight: number = 56;
  static readonly headerBarHeight: number = 42;
  static readonly subTabsHeight: number = 36;

  static cardBg(isDark: boolean): string {
    return isDark ? '#16171B' : '#FFFFFF';
  }

  static elevatedBg(isDark: boolean): string {
    return isDark ? '#1E2026' : '#FFFFFF';
  }

  static insetBg(isDark: boolean): string {
    return isDark ? '#24262D' : '#EEF1F6';
  }

  static cardBorder(isDark: boolean): string {
    return isDark ? '#14FFFFFF' : '#0D0F172A';
  }

  static glassBorder(isDark: boolean): string {
    return isDark ? '#1FFFFFFF' : '#40FFFFFF';
  }

  static floatingShadow(isDark: boolean): ShadowOptions {
    if (isDark) {
      return { radius: 18, color: '#66000000', offsetX: 0, offsetY: 6 };
    }
    return { radius: 18, color: '#1A0F172A', offsetX: 0, offsetY: 6 };
  }

  static accentTint(accent: string, isDark: boolean): string {
    return chromeColorWithAlpha(accent, isDark ? '26' : '1A');
  }

  static accentBorder(accent: string, isDark: boolean): string {
    return chromeColorWithAlpha(accent, isDark ? '4D' : '33');
  }

  static titleColor(isDark: boolean): string {
    return isDark ? '#F5F7FA' : '#0F172A';
  }

  static secondaryTextColor(isDark: boolean): string {
    return isDark ? '#A5AEBC' : '#475569';
  }
}

export class ChromeActionCallbacks {
  static onSearchTap: () => void = () => {};
  static onAvatarTap: () => void = () => {};
  static onMessageTap: () => void = () => {};
  static onSubTabTap: (index: number) => void = (_index: number) => {};
  static onDockTap: (index: number) => void = (_index: number) => {};
}

function ensureBool(key: string, value: boolean): void {
  if (AppStorage.get<boolean>(key) === undefined) {
    AppStorage.setOrCreate<boolean>(key, value);
  }
}

function ensureNumber(key: string, value: number): void {
  if (AppStorage.get<number>(key) === undefined) {
    AppStorage.setOrCreate<number>(key, value);
  }
}

function ensureString(key: string, value: string): void {
  if (AppStorage.get<string>(key) === undefined) {
    AppStorage.setOrCreate<string>(key, value);
  }
}

/** Pre-populates AppStorage keys with safe defaults before first ArkUI render. */
export function initNativeChromeStorage(): void {
  ensureBool(CHROME_KEY_VISIBLE, false);
  ensureNumber(CHROME_KEY_ACTIVE_SHELL_TAB, 0);
  ensureBool(CHROME_KEY_SHOW_HOME_HEADER, false);
  ensureBool(CHROME_KEY_SHOW_SUB_TABS, false);
  ensureBool(CHROME_KEY_SHOW_TOP_BLUR, false);
  ensureBool(CHROME_KEY_SHOW_DOCK, false);
  ensureNumber(CHROME_KEY_DOCK_HIDE_FRACTION, 0);
  ensureNumber(CHROME_KEY_HEADER_FADE, 0);
  ensureNumber(CHROME_KEY_SINK_PROGRESS, 0);
  ensureBool(CHROME_KEY_IS_DARK, false);
  ensureString(CHROME_KEY_ACCENT_COLOR, '#FB7299');
  ensureBool(CHROME_KEY_GLASS_ENABLED, true);
  ensureBool(CHROME_KEY_REDUCE_MOTION, false);
  ensureBool(CHROME_KEY_IS_LEFT_HANDED, false);
  ensureString(CHROME_KEY_SEARCH_HINT, '搜视频、番剧或 UP 主');
  ensureString(CHROME_KEY_AVATAR_URL, '');
  ensureBool(CHROME_KEY_IS_LOGIN, false);
  ensureBool(CHROME_KEY_IS_ANONYMOUS, false);
  ensureNumber(CHROME_KEY_UNREAD_COUNT, 0);
  ensureString(CHROME_KEY_HOME_TABS_JSON, DEFAULT_HOME_TABS_JSON);
  ensureNumber(CHROME_KEY_HOME_TAB_INDEX, 1);
  ensureNumber(CHROME_KEY_HOME_TAB_POSITION, 1);
  ensureString(CHROME_KEY_DOCK_ITEMS_JSON, DEFAULT_DOCK_ITEMS_JSON);
  ensureNumber(CHROME_KEY_STATUS_BAR_INSET, 0);
  ensureNumber(CHROME_KEY_BOTTOM_INSET, 0);
}

export function parseHomeTabs(raw: string): Array<string> {
  if (raw.length === 0) {
    return ['推荐', '热门', '直播'];
  }
  try {
    const parsed: Object = JSON.parse(raw) as Object;
    if (Array.isArray(parsed)) {
      const result: Array<string> = [];
      const arr: Array<Object> = parsed as Array<Object>;
      for (let i: number = 0; i < arr.length; i++) {
        const label: string = String(arr[i] ?? '').trim();
        if (label.length > 0) {
          result.push(label);
        }
      }
      if (result.length > 0) {
        return result;
      }
    }
  } catch (_) {}
  return ['推荐', '热门', '直播'];
}

export function parseDockItems(raw: string): Array<DockItemSpec> {
  const fallback: Array<DockItemSpec> = [
    { key: 'home', label: '首页', badgeCount: 0 },
    { key: 'dynamics', label: '动态', badgeCount: 0 },
    { key: 'mine', label: '我的', badgeCount: 0 },
  ];
  if (raw.length === 0) {
    return fallback;
  }
  try {
    const parsed: Object = JSON.parse(raw) as Object;
    if (Array.isArray(parsed)) {
      const result: Array<DockItemSpec> = [];
      const arr: Array<Object> = parsed as Array<Object>;
      for (let i: number = 0; i < arr.length; i++) {
        const entry: Record<string, Object> = arr[i] as Record<string, Object>;
        if (entry !== null && entry !== undefined && typeof entry === 'object') {
          const key: string = String(entry['key'] ?? 'home');
          const label: string = String(entry['label'] ?? '');
          const badge: number = Number(entry['badgeCount'] ?? 0);
          result.push({
            key: key,
            label: label.length > 0 ? label : key,
            badgeCount: Number.isFinite(badge) && badge > 0 ? Math.floor(badge) : 0,
          });
        }
      }
      if (result.length > 0) {
        return result;
      }
    }
  } catch (_) {}
  return fallback;
}
