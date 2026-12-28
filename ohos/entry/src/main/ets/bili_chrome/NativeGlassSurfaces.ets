/**
 * Native HarmonyOS 7 HDS FrostedGlass capsule surface & single-pass GPU progressive
 * top blur curve ported directly from `biliharmony@5a045bc` (`ImmersiveSurfaces.ets`
 * & `GlassHeaderBar.ets`).
 */
import { DividerMode, hdsMaterial, HdsTabs } from '@kit.UIDesignKit';
import {
  CHROME_KEY_GLASS_ENABLED,
  CHROME_KEY_HEADER_FADE,
  CHROME_KEY_IS_DARK,
  CHROME_KEY_STATUS_BAR_INSET,
  ChromeSurfaceTokens,
  isImmersiveUiSupported,
} from './NativeChromeState';

/**
 * Native single-pass GPU top progressive blur curve matching HarmonyOS system
 * negative screen (`SCBNegativeScreen10`) & `biliharmony@5a045bc`.
 */
export function topProgressiveBlurOptions(
  statusBarInset: number,
  viewportHeight: number,
  extraSpan: number = 96,
): LinearGradientBlurOptions {
  const safeInset: number = Number.isFinite(statusBarInset) && statusBarInset > 0 ? statusBarInset : 0;
  const safeHeight: number = Number.isFinite(viewportHeight) && viewportHeight > 400 ? viewportHeight : 800;
  const endStop: number = Math.min(0.24, Math.max(0.10, (safeInset + extraSpan) / safeHeight));
  return {
    fractionStops: [
      [1.0, 0.0],
      [0.70, endStop * 0.46],
      [0.52, endStop * 0.66],
      [0.34, endStop * 0.80],
      [0.16, endStop * 0.90],
      [0.06, endStop * 0.96],
      [0.0, endStop],
    ],
    direction: GradientDirection.Bottom,
  };
}

/**
 * True RenderService `MaterialNGFilter[FrostedGlass]` capsule via `HdsTabs` +
 * `hdsMaterial.MaterialType.IMMERSIVE` (`MaterialLevel.EXQUISITE`).
 */
@Component
export struct NativeGlassCapsuleSurface {
  @StorageProp(CHROME_KEY_IS_DARK) isDark: boolean = false;
  @StorageProp(CHROME_KEY_GLASS_ENABLED) glassOn: boolean = true;
  @Prop surfaceHeight: number = 36;
  @Prop initialWidth: number = 270;
  @Prop explicitWidth: number = 0;
  @Prop clearSurface: boolean = true;
  @State measuredWidth: number = 270;

  aboutToAppear(): void {
    const seed: number = this.explicitWidth > 0
      ? this.explicitWidth
      : (this.initialWidth > 0 ? this.initialWidth : this.surfaceHeight);
    this.measuredWidth = Math.max(this.surfaceHeight, seed);
  }

  private effectiveWidth(): number {
    if (this.explicitWidth > 0) {
      return Math.max(this.surfaceHeight, this.explicitWidth);
    }
    return Math.max(this.surfaceHeight, this.measuredWidth);
  }

  build() {
    if (this.glassOn && isImmersiveUiSupported()) {
      Stack({ alignContent: Alignment.Center }) {
        HdsTabs({ barPosition: BarPosition.End }) {
          TabContent() {}.tabBar('')
        }
        .width('100%')
        .height(this.surfaceHeight)
        .barHeight(this.surfaceHeight)
        .clip(false)
        .divider({ mode: DividerMode.NONE })
        .barOverlap(true)
        .scrollable(false)
        .barFloatingStyle({
          barWidth: {
            smallWidth: this.effectiveWidth(),
            mediumWidth: this.effectiveWidth(),
            largeWidth: this.effectiveWidth(),
          },
          barSideMargin: 0,
          barBottomMargin: 0,
          gradientMask: { maskColor: Color.Transparent, maskHeight: 0 },
          systemMaterialEffect: {
            materialType: hdsMaterial.MaterialType.IMMERSIVE,
            materialLevel: this.clearSurface
              ? hdsMaterial.MaterialLevel.EXQUISITE
              : hdsMaterial.MaterialLevel.GENTLE,
          },
        })
        .barBackgroundColor(Color.Transparent)
        .hitTestBehavior(HitTestMode.None)
        .onAreaChange((_old: Area, area: Area): void => {
          if (this.explicitWidth > 0) return;
          const width: number = Number(area.width);
          if (Number.isFinite(width) && width > 0 && Math.abs(width - this.measuredWidth) > 0.5) {
            this.measuredWidth = width;
          }
        })

        // Exact hairline glass rim + subtle specular top sheen from biliharmony@5a045bc.
        Column()
          .width('100%')
          .height(this.surfaceHeight)
          .borderRadius(this.surfaceHeight / 2)
          .border({
            width: 0.75,
            color: ChromeSurfaceTokens.glassBorder(this.isDark),
          })
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: this.isDark
              ? [['#18FFFFFF', 0.0], ['#00FFFFFF', 0.45]]
              : [['#38FFFFFF', 0.0], ['#00FFFFFF', 0.45]],
          })
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
      .height(this.surfaceHeight)
      .borderRadius(this.surfaceHeight / 2)
      .shadow(ChromeSurfaceTokens.floatingShadow(this.isDark))
      .hitTestBehavior(HitTestMode.None)
    } else {
      Stack() {
        Column()
          .width('100%')
          .height(this.surfaceHeight)
          .borderRadius(this.surfaceHeight / 2)
          .backgroundColor(this.glassOn
            ? Color.Transparent
            : (this.clearSurface
              ? ChromeSurfaceTokens.cardBg(this.isDark)
              : ChromeSurfaceTokens.insetBg(this.isDark)))
          .backgroundEffect(this.glassOn ? {
            radius: this.clearSurface ? 36 : 24,
            saturation: 1.5,
            brightness: this.isDark ? 1.04 : 1.06,
            color: this.clearSurface
              ? (this.isDark ? '#42161B26' : '#3CFFFFFF')
              : (this.isDark ? '#58161A24' : '#52FFFFFF'),
          } : undefined)
          .border({
            width: this.clearSurface ? 0.85 : 0.75,
            color: this.glassOn
              ? ChromeSurfaceTokens.glassBorder(this.isDark)
              : ChromeSurfaceTokens.cardBorder(this.isDark),
          })
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
      .height(this.surfaceHeight)
      .borderRadius(this.surfaceHeight / 2)
      .shadow(this.clearSurface
        ? { radius: 16, color: this.isDark ? '#66000000' : '#1F0F172A', offsetX: 0, offsetY: 4 }
        : { radius: 8, color: this.isDark ? '#33000000' : '#120F172A', offsetX: 0, offsetY: 2 })
      .hitTestBehavior(HitTestMode.None)
    }
  }
}

/**
 * Soft top status-bar mist matching `HeaderBackdrop` (`clearSurface: true`) in
 * `biliharmony@5a045bc` `GlassHeaderBar.ets`, pairing with single-pass GPU
 * `linearGradientBlur` on `FlutterPage`.
 */
@Component
export struct NativeHeaderBackdrop {
  @StorageProp(CHROME_KEY_STATUS_BAR_INSET) statusBarInset: number = 0;
  @StorageProp(CHROME_KEY_IS_DARK) isDark: boolean = false;
  @StorageProp(CHROME_KEY_GLASS_ENABLED) glassOn: boolean = true;
  @StorageProp(CHROME_KEY_HEADER_FADE) fade: number = 0;
  @Prop withChannels: boolean = true;

  private fullHeight(): number {
    return this.statusBarInset + (this.withChannels ? 104 : 72);
  }

  private collapseOffset(): number {
    const travel: number = this.withChannels ? 47 : 26;
    return travel * Math.min(1, Math.max(0, this.fade));
  }

  private topMistColors(): Array<[ResourceColor, number]> {
    if (this.glassOn) {
      return this.isDark
        ? [['#A60B0E14', 0.0], ['#5E0B0E14', 0.42], ['#1F0B0E14', 0.74], ['#000B0E14', 1.0]]
        : [['#A6F2F4F7', 0.0], ['#5EF2F4F7', 0.42], ['#1FF2F4F7', 0.74], ['#00F2F4F7', 1.0]];
    }
    return this.isDark
      ? [['#F2000000', 0.0], ['#D9000000', 0.58], ['#73000000', 0.84], ['#00000000', 1.0]]
      : [['#F2F2F4F7', 0.0], ['#D9F2F4F7', 0.58], ['#73F2F4F7', 0.84], ['#00F2F4F7', 1.0]];
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height(this.statusBarInset + (this.glassOn ? 88 : 96))
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: this.topMistColors(),
        })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height(this.fullHeight())
    .translate({ y: -this.collapseOffset() })
    .hitTestBehavior(HitTestMode.None)
  }
}
