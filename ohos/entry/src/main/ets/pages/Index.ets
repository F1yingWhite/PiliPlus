import common from '@ohos.app.ability.common';
import { display } from '@kit.ArkUI';
import { FlutterPage } from '@ohos/flutter_ohos';
import {
  CHROME_KEY_GLASS_ENABLED,
  CHROME_KEY_SHOW_DOCK,
  CHROME_KEY_SHOW_HOME_HEADER,
  CHROME_KEY_SHOW_SUB_TABS,
  CHROME_KEY_SHOW_TOP_BLUR,
  CHROME_KEY_SINK_PROGRESS,
  CHROME_KEY_STATUS_BAR_INSET,
  CHROME_KEY_VISIBLE,
  initNativeChromeStorage,
  isImmersiveUiSupported,
} from '../bili_chrome/NativeChromeState';
import { NativeHeaderBackdrop, topProgressiveBlurOptions } from '../bili_chrome/NativeGlassSurfaces';
import {
  NativeFloatingDockPill,
  NativeFloatingSubTabsPill,
  NativeHeaderAvatarPill,
  NativeHeaderMessagePill,
  NativeHeaderSearchPill,
} from '../bili_chrome/NativeHdsChromeOverlay';

let storage = LocalStorage.getShared();
const EVENT_BACK_PRESS = 'EVENT_BACK_PRESS';

function initialViewportWidthVp(): number {
  try {
    const info: display.Display = display.getDefaultDisplaySync();
    return info.densityPixels > 0 ? info.width / info.densityPixels : 390;
  } catch (_) {
    return 390;
  }
}

function initialViewportHeightVp(): number {
  try {
    const info: display.Display = display.getDefaultDisplaySync();
    return info.densityPixels > 0 ? info.height / info.densityPixels : 840;
  } catch (_) {
    return 840;
  }
}

@Entry(storage)
@Component
struct Index {
  private context = getContext(this) as common.UIAbilityContext;
  @LocalStorageLink('viewId') viewId: string = '';

  @StorageProp(CHROME_KEY_VISIBLE) chromeVisible: boolean = false;
  @StorageProp(CHROME_KEY_SHOW_HOME_HEADER) showHomeHeader: boolean = false;
  @StorageProp(CHROME_KEY_SHOW_SUB_TABS) showSubTabs: boolean = false;
  @StorageProp(CHROME_KEY_SHOW_TOP_BLUR) showTopBlur: boolean = false;
  @StorageProp(CHROME_KEY_SHOW_DOCK) showDock: boolean = false;
  @StorageProp(CHROME_KEY_GLASS_ENABLED) glassEnabled: boolean = true;
  @StorageProp(CHROME_KEY_SINK_PROGRESS) sinkProgress: number = 0;
  @StorageProp(CHROME_KEY_STATUS_BAR_INSET) statusBarInset: number = 0;
  @State viewportWidth: number = initialViewportWidthVp();
  @State viewportHeight: number = initialViewportHeightVp();

  aboutToAppear(): void {
    initNativeChromeStorage();
  }

  private effectiveTopBlurRadius(): number {
    if (!this.chromeVisible || !this.showTopBlur || !this.glassEnabled) {
      return 0;
    }
    const sink: number = Math.min(1, Math.max(0, this.sinkProgress));
    if (sink >= 0.85) {
      return 0;
    }
    return 32 * (1 - sink);
  }

  private headerOpacity(): number {
    const sink: number = Math.min(1, Math.max(0, this.sinkProgress));
    return Math.max(0, Math.min(1, 1 - sink * 0.55));
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // Layer 0: Pure untouched FlutterPage XComponent (NO HCPP, NO PlatformView)
      // with HarmonyOS native single-pass GPU linearGradientBlur on the top bar band.
      Column() {
        FlutterPage({ viewId: this.viewId })
      }
      .width('100%')
      .height('100%')
      .linearGradientBlur(
        this.effectiveTopBlurRadius(),
        topProgressiveBlurOptions(this.statusBarInset, this.viewportHeight),
      )

      // Layer 1..N: Tight-bounded direct siblings of FlutterPage so each pill
      // cleanly consumes its own taps (never bleeding through to video cards),
      // while all non-pill area has zero ArkUI hit target.
      if (isImmersiveUiSupported() && this.chromeVisible) {
        if (this.showHomeHeader || this.showSubTabs) {
          NativeHeaderBackdrop({ withChannels: this.showSubTabs })
            .opacity(this.headerOpacity())
        }

        if (this.showHomeHeader) {
          NativeHeaderAvatarPill({ viewportWidth: this.viewportWidth })
          NativeHeaderSearchPill({ viewportWidth: this.viewportWidth })
        }

        if (this.showSubTabs) {
          NativeFloatingSubTabsPill({ viewportWidth: this.viewportWidth })
        }

        if (this.showHomeHeader) {
          NativeHeaderMessagePill({ viewportWidth: this.viewportWidth })
        }

        if (this.showDock) {
          NativeFloatingDockPill({
            viewportWidth: this.viewportWidth,
            viewportHeight: this.viewportHeight,
          })
        }
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_old: Area, area: Area): void => {
      const w: number = Number(area.width);
      const h: number = Number(area.height);
      if (Number.isFinite(w) && w > 0 && Math.abs(w - this.viewportWidth) > 0.5) {
        this.viewportWidth = w;
      }
      if (Number.isFinite(h) && h > 0 && Math.abs(h - this.viewportHeight) > 0.5) {
        this.viewportHeight = h;
      }
    })
  }

  onBackPress(): boolean {
    this.context.eventHub.emit(EVENT_BACK_PRESS);
    return true;
  }
}
