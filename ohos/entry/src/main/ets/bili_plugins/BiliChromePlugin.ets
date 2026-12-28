import {
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult,
} from '@ohos/flutter_ohos';
import AbilityAware from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/ability/AbilityAware';
import { AbilityPluginBinding } from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/ability/AbilityPluginBinding';
import {
  FlutterPlugin,
  FlutterPluginBinding,
} from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/FlutterPlugin';
import { common } from '@kit.AbilityKit';
import { display, window } from '@kit.ArkUI';
import {
  CHROME_KEY_ACCENT_COLOR,
  CHROME_KEY_ACTIVE_SHELL_TAB,
  CHROME_KEY_AVATAR_URL,
  CHROME_KEY_BOTTOM_INSET,
  CHROME_KEY_DOCK_HIDE_FRACTION,
  CHROME_KEY_DOCK_ITEMS_JSON,
  CHROME_KEY_GLASS_ENABLED,
  CHROME_KEY_HEADER_FADE,
  CHROME_KEY_HOME_TAB_INDEX,
  CHROME_KEY_HOME_TAB_POSITION,
  CHROME_KEY_HOME_TABS_JSON,
  CHROME_KEY_IS_ANONYMOUS,
  CHROME_KEY_IS_DARK,
  CHROME_KEY_IS_LEFT_HANDED,
  CHROME_KEY_IS_LOGIN,
  CHROME_KEY_REDUCE_MOTION,
  CHROME_KEY_SEARCH_HINT,
  CHROME_KEY_SHOW_DOCK,
  CHROME_KEY_SHOW_HOME_HEADER,
  CHROME_KEY_SHOW_SUB_TABS,
  CHROME_KEY_SHOW_TOP_BLUR,
  CHROME_KEY_SINK_PROGRESS,
  CHROME_KEY_STATUS_BAR_INSET,
  CHROME_KEY_UNREAD_COUNT,
  CHROME_KEY_VISIBLE,
  ChromeActionCallbacks,
  initNativeChromeStorage,
  isImmersiveUiSupported,
} from '../bili_chrome/NativeChromeState';

/**
 * Flutter <-> ArkUI MethodChannel plugin (`com.piliplus.harmony/chrome`) driving
 * the native HarmonyOS 7 HDS `HdsTabs` glass chrome overlay in `Index.ets`.
 */
export class BiliChromePlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private channel: MethodChannel | null = null;
  private abilityContext: common.UIAbilityContext | null = null;

  getUniqueClassName(): string {
    return 'BiliChromePlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    initNativeChromeStorage();
    this.channel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/chrome');
    this.channel.setMethodCallHandler(this);
    this.bindActionCallbacks();
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.channel?.setMethodCallHandler(null);
    this.channel = null;
    ChromeActionCallbacks.onSearchTap = () => {};
    ChromeActionCallbacks.onAvatarTap = () => {};
    ChromeActionCallbacks.onMessageTap = () => {};
    ChromeActionCallbacks.onSubTabTap = (_index: number) => {};
    ChromeActionCallbacks.onDockTap = (_index: number) => {};
    AppStorage.setOrCreate<boolean>(CHROME_KEY_VISIBLE, false);
    AppStorage.setOrCreate<boolean>(CHROME_KEY_SHOW_TOP_BLUR, false);
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityContext = binding.getAbility().context;
    this.seedWindowInsets();
  }

  onDetachedFromAbility(): void {
    this.abilityContext = null;
  }

  private bindActionCallbacks(): void {
    ChromeActionCallbacks.onSearchTap = (): void => {
      this.channel?.invokeMethod('onSearchTap', null);
    };
    ChromeActionCallbacks.onAvatarTap = (): void => {
      this.channel?.invokeMethod('onAvatarTap', null);
    };
    ChromeActionCallbacks.onMessageTap = (): void => {
      this.channel?.invokeMethod('onMessageTap', null);
    };
    ChromeActionCallbacks.onSubTabTap = (index: number): void => {
      const args: Record<string, Object> = { 'index': index };
      this.channel?.invokeMethod('onSubTabTap', args);
    };
    ChromeActionCallbacks.onDockTap = (index: number): void => {
      const args: Record<string, Object> = { 'index': index };
      this.channel?.invokeMethod('onDockTap', args);
    };
  }

  private seedWindowInsets(): void {
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null) return;
    window.getLastWindow(ctx).then((win: window.Window): void => {
      try {
        const density: number = display.getDefaultDisplaySync().densityPixels || 1;
        const sysArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
        const topVp: number = sysArea.topRect.height / density;
        if (topVp > 0 && topVp <= 100 && (AppStorage.get<number>(CHROME_KEY_STATUS_BAR_INSET) ?? 0) <= 0) {
          AppStorage.setOrCreate<number>(CHROME_KEY_STATUS_BAR_INSET, topVp);
        }
        let bottomVp: number = sysArea.bottomRect.height / density;
        try {
          const indArea: window.AvoidArea =
            win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
          bottomVp = Math.max(bottomVp, indArea.bottomRect.height / density);
        } catch (_) {}
        if (bottomVp > 0 && bottomVp <= 80 && (AppStorage.get<number>(CHROME_KEY_BOTTOM_INSET) ?? 0) <= 0) {
          AppStorage.setOrCreate<number>(CHROME_KEY_BOTTOM_INSET, bottomVp);
        }
      } catch (_) {}
    }).catch((): void => {});
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    const method: string = call.method;
    if (method === 'isSupported') {
      result.success(isImmersiveUiSupported());
      return;
    }
    if (method === 'updateState') {
      this.applyStatePatch(call);
      result.success(null);
      return;
    }
    result.notImplemented();
  }

  private applyStatePatch(call: MethodCall): void {
    this.setBoolIfPresent(call, 'visible', CHROME_KEY_VISIBLE);
    this.setNumberIfPresent(call, 'activeShellTab', CHROME_KEY_ACTIVE_SHELL_TAB);
    this.setBoolIfPresent(call, 'showHomeHeader', CHROME_KEY_SHOW_HOME_HEADER);
    this.setBoolIfPresent(call, 'showSubTabs', CHROME_KEY_SHOW_SUB_TABS);
    this.setBoolIfPresent(call, 'showTopBlur', CHROME_KEY_SHOW_TOP_BLUR);
    this.setBoolIfPresent(call, 'showDock', CHROME_KEY_SHOW_DOCK);
    this.setNumberIfPresent(call, 'dockHideFraction', CHROME_KEY_DOCK_HIDE_FRACTION);
    this.setNumberIfPresent(call, 'headerFade', CHROME_KEY_HEADER_FADE);
    this.setNumberIfPresent(call, 'sinkProgress', CHROME_KEY_SINK_PROGRESS);
    this.setBoolIfPresent(call, 'isDark', CHROME_KEY_IS_DARK);
    this.setStringIfPresent(call, 'accentColor', CHROME_KEY_ACCENT_COLOR);
    this.setBoolIfPresent(call, 'glassEnabled', CHROME_KEY_GLASS_ENABLED);
    this.setBoolIfPresent(call, 'reduceMotion', CHROME_KEY_REDUCE_MOTION);
    this.setBoolIfPresent(call, 'isLeftHanded', CHROME_KEY_IS_LEFT_HANDED);
    this.setStringIfPresent(call, 'searchHint', CHROME_KEY_SEARCH_HINT);
    this.setStringIfPresent(call, 'avatarUrl', CHROME_KEY_AVATAR_URL);
    this.setBoolIfPresent(call, 'isLogin', CHROME_KEY_IS_LOGIN);
    this.setBoolIfPresent(call, 'isAnonymous', CHROME_KEY_IS_ANONYMOUS);
    this.setNumberIfPresent(call, 'unreadCount', CHROME_KEY_UNREAD_COUNT);
    this.setStringIfPresent(call, 'homeTabsJson', CHROME_KEY_HOME_TABS_JSON);
    this.setNumberIfPresent(call, 'homeTabIndex', CHROME_KEY_HOME_TAB_INDEX);
    this.setNumberIfPresent(call, 'homeTabPosition', CHROME_KEY_HOME_TAB_POSITION);
    this.setStringIfPresent(call, 'dockItemsJson', CHROME_KEY_DOCK_ITEMS_JSON);
    this.setNumberIfPresent(call, 'statusBarInset', CHROME_KEY_STATUS_BAR_INSET);
    this.setNumberIfPresent(call, 'bottomInset', CHROME_KEY_BOTTOM_INSET);
  }

  private setBoolIfPresent(call: MethodCall, argKey: string, storageKey: string): void {
    if (!call.hasArgument(argKey)) return;
    const raw: Object = call.argument(argKey);
    if (typeof raw !== 'boolean') return;
    const next: boolean = raw as boolean;
    if (AppStorage.get<boolean>(storageKey) !== next) {
      AppStorage.setOrCreate<boolean>(storageKey, next);
    }
  }

  private setNumberIfPresent(call: MethodCall, argKey: string, storageKey: string): void {
    if (!call.hasArgument(argKey)) return;
    const raw: Object = call.argument(argKey);
    if (typeof raw !== 'number') return;
    const next: number = raw as number;
    if (!Number.isFinite(next)) return;
    if (AppStorage.get<number>(storageKey) !== next) {
      AppStorage.setOrCreate<number>(storageKey, next);
    }
  }

  private setStringIfPresent(call: MethodCall, argKey: string, storageKey: string): void {
    if (!call.hasArgument(argKey)) return;
    const raw: Object = call.argument(argKey);
    if (typeof raw !== 'string') return;
    const next: string = raw as string;
    if (AppStorage.get<string>(storageKey) !== next) {
      AppStorage.setOrCreate<string>(storageKey, next);
    }
  }
}
