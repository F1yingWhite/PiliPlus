import { AbilityConstant, Configuration, ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { FlutterAbility, FlutterEngine, MethodCall, MethodResult } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { BiliPlayerPlugin } from '../bili_plugins/BiliPlayerPlugin';
import { BiliDevicePlugin } from '../bili_plugins/BiliDevicePlugin';
import { BiliPipPlugin } from '../bili_plugins/BiliPipPlugin';
import { BiliAvMuxPlugin } from '../bili_plugins/BiliAvMuxPlugin';
import { BiliAvSessionPlugin } from '../bili_plugins/BiliAvSessionPlugin';
import { BiliMediaExportPlugin } from '../bili_plugins/BiliMediaExportPlugin';

export default class EntryAbility extends FlutterAbility {
  private playerPlugin: BiliPlayerPlugin | null = null;
  private devicePlugin: BiliDevicePlugin | null = null;
  private hostMainWindow: window.Window | null = null;
  private windowStageGen: number = 0;
  private lastColorMode: ConfigurationConstant.ColorMode | undefined = undefined;

  onWindowStageCreate(windowStage: window.WindowStage): void {
    super.onWindowStageCreate(windowStage);
    try {
      const currentColorMode: ConfigurationConstant.ColorMode | undefined = this.context.config.colorMode;
      this.lastColorMode = currentColorMode;
      const gen: number = ++this.windowStageGen;
      windowStage.getMainWindow().then((win: window.Window): void => {
        if (gen !== this.windowStageGen) return;
        this.hostMainWindow = win;
        this.playerPlugin?.setMainWindow(win);
        if (this.devicePlugin !== null) {
          this.devicePlugin.setMainWindow(win);
          this.devicePlugin.applySystemBarForCurrentMode(this.context.config.colorMode);
        } else {
          this.applySystemBarContrast(win, this.context.config.colorMode);
        }
      }).catch((): void => {});
    } catch (_) {}
  }

  onForeground(): void {
    super.onForeground();
    this.playerPlugin?.onAppForeground();
    this.devicePlugin?.onAppForeground();
  }

  onBackground(): void {
    this.playerPlugin?.onAppBackground();
    this.devicePlugin?.onAppBackground();
    super.onBackground();
  }

  onWindowStageDestroy(): void {
    this.windowStageGen++;
    this.hostMainWindow = null;
    this.devicePlugin?.setMainWindow(null);
    this.playerPlugin?.setMainWindow(null);
    super.onWindowStageDestroy();
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    super.onConfigurationUpdate(newConfig);
    try {
      const nextColorMode: ConfigurationConstant.ColorMode | undefined = newConfig.colorMode;
      if (nextColorMode !== undefined) {
        const modeChanged: boolean = nextColorMode !== this.lastColorMode;
        if (modeChanged) {
          this.lastColorMode = nextColorMode;
        }
        if (this.devicePlugin !== null) {
          const followingSystem: boolean = this.devicePlugin.isFollowingSystemColorMode();
          if (followingSystem && (modeChanged || this.devicePlugin.consumePendingSystemColorModeSync())) {
            this.devicePlugin.applySystemBarForCurrentMode(nextColorMode);
          }
        } else if (modeChanged && this.hostMainWindow !== null) {
          this.applySystemBarContrast(this.hostMainWindow, nextColorMode);
        }
      }
    } catch (_) {}
  }

  configureFlutterEngine(flutterEngine: FlutterEngine): void {
    super.configureFlutterEngine(flutterEngine);
    // Register host plugins BEFORE GeneratedPluginRegistrant so a third-party
    // plugin throwing in onDetachedFromAbility() cannot skip host cleanup.
    const playerPlugin: BiliPlayerPlugin = new BiliPlayerPlugin();
    this.playerPlugin = playerPlugin;
    const devicePlugin: BiliDevicePlugin = new BiliDevicePlugin();
    this.devicePlugin = devicePlugin;
    flutterEngine.getPlugins()?.add(playerPlugin);
    flutterEngine.getPlugins()?.add(devicePlugin);
    if (this.hostMainWindow !== null) {
      playerPlugin.setMainWindow(this.hostMainWindow);
      devicePlugin.setMainWindow(this.hostMainWindow);
      devicePlugin.applySystemBarForCurrentMode(this.context.config.colorMode);
    }
    flutterEngine.getPlugins()?.add(new BiliPipPlugin());
    flutterEngine.getPlugins()?.add(new BiliAvMuxPlugin());
    flutterEngine.getPlugins()?.add(new BiliAvSessionPlugin());
    flutterEngine.getPlugins()?.add(new BiliMediaExportPlugin());
    GeneratedPluginRegistrant.registerWith(flutterEngine);
    // Disable flutter_ohos's release-mode auto-DPR shrink on RenderFlex overflow
    // (`flutter/displaymetrics`), which shrinks the whole UI when collapsing the video header.
    flutterEngine.getDisplayMetricsChannel()?.channel.setMethodCallHandler({
      onMethodCall(_call: MethodCall, result: MethodResult): void {
        result.success(false);
      }
    });
  }

  cleanUpFlutterEngine(flutterEngine: FlutterEngine): void {
    this.devicePlugin?.setMainWindow(null);
    this.playerPlugin?.setMainWindow(null);
    this.devicePlugin = null;
    this.playerPlugin = null;
    super.cleanUpFlutterEngine(flutterEngine);
  }

  onDestroy(): void {
    this.windowStageGen++;
    this.hostMainWindow = null;
    this.devicePlugin?.setMainWindow(null);
    this.playerPlugin?.setMainWindow(null);
    this.devicePlugin = null;
    this.playerPlugin = null;
    super.onDestroy();
  }

  onMemoryLevel(level: AbilityConstant.MemoryLevel): void {
    super.onMemoryLevel(level);
    if (
      level === AbilityConstant.MemoryLevel.MEMORY_LEVEL_LOW ||
      level === AbilityConstant.MemoryLevel.MEMORY_LEVEL_CRITICAL
    ) {
      this.playerPlugin?.trimMemory();
    }
    if (level === AbilityConstant.MemoryLevel.MEMORY_LEVEL_LOW) {
      this.getFlutterAbilityAndEntryDelegate()?.onLowMemory();
    }
  }

  private applySystemBarContrast(
    win: window.Window,
    colorMode: ConfigurationConstant.ColorMode | undefined,
  ): void {
    const isDark: boolean = colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    const contentColor: string = isDark ? '#FFFFFF' : '#000000';
    win.setWindowSystemBarProperties({
      statusBarContentColor: contentColor,
      navigationBarContentColor: contentColor,
    }).catch((): void => {});
  }
}
