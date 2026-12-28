/**
 * Native HarmonyOS 7 HDS chrome components rendered as direct, tight-bounded
 * siblings of `FlutterPage` in `Index.ets`'s root `Stack`.
 *
 * CRITICAL HIT-TEST ARCHITECTURE:
 * None of these interactive capsules live inside a full-screen
 * `HitTestMode.Transparent` overlay (which in ArkUI propagates clicks on
 * children through to sibling `FlutterPage`). Instead, each capsule is a direct
 * sibling positioned to its exact pill bounds with `HitTestMode.Default`, so:
 * - Taps inside Search / Avatar / SubTabs / Message Bell / Bottom Dock are 100%
 *   consumed by ArkUI and NEVER bleed through to Flutter cards underneath.
 * - Every pixel outside those pills has no ArkUI hit target at all, so 100% of
 *   feed scrolls and video card taps go straight into `FlutterPage`.
 */
import { curves, LengthMetrics } from '@kit.ArkUI';
import { DividerMode, hdsMaterial, HdsTabs } from '@kit.UIDesignKit';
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
  CHROME_KEY_SHOW_HOME_HEADER,
  CHROME_KEY_SINK_PROGRESS,
  CHROME_KEY_STATUS_BAR_INSET,
  CHROME_KEY_UNREAD_COUNT,
  ChromeActionCallbacks,
  chromeColorWithAlpha,
  ChromeSurfaceTokens,
  DEFAULT_DOCK_ITEMS_JSON,
  DEFAULT_HOME_TABS_JSON,
  DockItemSpec,
  isImmersiveUiSupported,
  parseDockItems,
  parseHomeTabs,
} from './NativeChromeState';
import { NativeGlassCapsuleSurface } from './NativeGlassSurfaces';

/** Top circular avatar button positioned directly at its 42x42vp bounds. */
@Component
export struct NativeHeaderAvatarPill {
  @Prop viewportWidth: number = 390;
  @StorageProp(CHROME_KEY_STATUS_BAR_INSET) statusBarInset: number = 0;
  @StorageProp(CHROME_KEY_IS_DARK) isDark: boolean = false;
  @StorageProp(CHROME_KEY_ACCENT_COLOR) accent: string = '#FB7299';
  @StorageProp(CHROME_KEY_SINK_PROGRESS) sinkProgress: number = 0;
  @StorageProp(CHROME_KEY_REDUCE_MOTION) reduceMotion: boolean = false;
  @StorageProp(CHROME_KEY_IS_LEFT_HANDED) @Watch('onHandednessChanged') isLeftHanded: boolean = false;
  @StorageProp(CHROME_KEY_AVATAR_URL) @Watch('onAvatarUrlChanged') avatarUrl: string = '';
  @StorageProp(CHROME_KEY_IS_LOGIN) isLogin: boolean = false;
  @StorageProp(CHROME_KEY_IS_ANONYMOUS) isAnonymous: boolean = false;
  @State handPosition: number = 0;
  @State avatarError: boolean = false;

  aboutToAppear(): void {
    this.handPosition = this.isLeftHanded ? 1 : 0;
  }

  private onHandednessChanged(): void {
    const next: number = this.isLeftHanded ? 1 : 0;
    try {
      this.getUIContext().animateTo({
        duration: this.reduceMotion ? 0 : 180,
        curve: this.reduceMotion ? Curve.Linear : Curve.Friction,
      }, () => {
        this.handPosition = next;
      });
    } catch (_) {
      this.handPosition = next;
    }
  }

  private onAvatarUrlChanged(): void {
    this.avatarError = false;
  }

  private avatarX(): number {
    const size: number = ChromeSurfaceTokens.headerBarHeight;
    const leftX: number = 16;
    const rightX: number = Math.max(16, this.viewportWidth - 16 - size);
    return leftX + (rightX - leftX) * this.handPosition;
  }

  private headerOpacity(): number {
    const sink: number = Math.min(1, Math.max(0, this.sinkProgress));
    return Math.max(0, Math.min(1, 1 - sink * 0.55));
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.isLogin && this.avatarUrl.length > 0 && !this.avatarError) {
          Image(this.avatarUrl)
            .width(ChromeSurfaceTokens.headerBarHeight)
            .height(ChromeSurfaceTokens.headerBarHeight)
            .borderRadius(ChromeSurfaceTokens.headerBarHeight / 2)
            .objectFit(ImageFit.Cover)
            .interpolation(ImageInterpolation.Medium)
            .draggable(false)
            .clip(true)
            .onError(() => {
              this.avatarError = true;
            })
        } else {
          Stack({ alignContent: Alignment.Center }) {
            NativeGlassCapsuleSurface({
              surfaceHeight: ChromeSurfaceTokens.headerBarHeight,
              initialWidth: ChromeSurfaceTokens.headerBarHeight,
              explicitWidth: ChromeSurfaceTokens.headerBarHeight,
              clearSurface: true,
            })
            Image($r('app.media.ic_tab_mine_fill'))
              .width(21)
              .height(21)
              .renderMode(ImageRenderMode.Template)
              .fillColor(this.isLogin ? (this.isDark ? '#A5AEBC' : '#64748B') : this.accent)
              .hitTestBehavior(HitTestMode.None)
          }
          .width(ChromeSurfaceTokens.headerBarHeight)
          .height(ChromeSurfaceTokens.headerBarHeight)
          .borderRadius(ChromeSurfaceTokens.headerBarHeight / 2)
        }
      }
      .width('100%')
      .height('100%')
      .borderRadius(ChromeSurfaceTokens.headerBarHeight / 2)
      .border({
        width: 1.1,
        color: this.isDark ? '#4DFFFFFF' : '#CCFFFFFF',
      })
      .shadow({
        radius: 14,
        color: this.isDark ? '#59000000' : '#240F172A',
        offsetX: 0,
        offsetY: 4,
      })

      if (this.isLogin && this.isAnonymous) {
        Circle()
          .width(12)
          .height(12)
          .fill(ChromeSurfaceTokens.elevatedBg(this.isDark))
          .stroke(this.isDark ? '#E2E8F0' : '#334155')
          .strokeWidth(1.5)
          .margin({ right: 1, bottom: 1 })
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width(ChromeSurfaceTokens.headerBarHeight)
    .height(ChromeSurfaceTokens.headerBarHeight)
    .borderRadius(ChromeSurfaceTokens.headerBarHeight / 2)
    .position({ x: this.avatarX(), y: this.statusBarInset + 8 })
    .opacity(this.headerOpacity())
    .hitTestBehavior(HitTestMode.Default)
    .stateStyles({
      pressed: {
        .scale(this.reduceMotion ? { x: 1, y: 1 } : { x: 0.9, y: 0.9 })
        .opacity(0.86)
      },
      normal: {
        .scale({ x: 1, y: 1 })
        .opacity(this.headerOpacity())
      },
    })
    .animation({
      duration: this.reduceMotion ? 0 : 120,
      curve: this.reduceMotion ? Curve.Linear : Curve.Friction,
    })
    .accessibilityText('个人中心')
    .id('native-home-avatar-entry')
    .onClick(() => {
      ChromeActionCallbacks.onAvatarTap();
    })
  }
}

/** Wide FrostedGlass search capsule positioned directly at its pill bounds. */
@Component
export struct NativeHeaderSearchPill {
  @Prop viewportWidth: number = 390;
  @StorageProp(CHROME_KEY_STATUS_BAR_INSET) statusBarInset: number = 0;
  @StorageProp(CHROME_KEY_IS_DARK) isDark: boolean = false;
  @StorageProp(CHROME_KEY_HEADER_FADE) fade: number = 0;
  @StorageProp(CHROME_KEY_SINK_PROGRESS) sinkProgress: number = 0;
  @StorageProp(CHROME_KEY_REDUCE_MOTION) reduceMotion: boolean = false;
  @StorageProp(CHROME_KEY_IS_LEFT_HANDED) @Watch('onHandednessChanged') isLeftHanded: boolean = false;
  @StorageProp(CHROME_KEY_SEARCH_HINT) searchHint: string = '搜视频、番剧或 UP 主';
  @State handPosition: number = 0;

  aboutToAppear(): void {
    this.handPosition = this.isLeftHanded ? 1 : 0;
  }

  private onHandednessChanged(): void {
    const next: number = this.isLeftHanded ? 1 : 0;
    try {
      this.getUIContext().animateTo({
        duration: this.reduceMotion ? 0 : 180,
        curve: this.reduceMotion ? Curve.Linear : Curve.Friction,
      }, () => {
        this.handPosition = next;
      });
    } catch (_) {
      this.handPosition = next;
    }
  }

  private clampedFade(): number {
    return Math.min(1, Math.max(0, this.fade));
  }

  private effectiveOpacity(): number {
    const fadeOp: number = 1 - Math.min(1, Math.max(0, this.clampedFade() / 0.65));
    const sink: number = Math.min(1, Math.max(0, this.sinkProgress));
    const sinkOp: number = Math.max(0, Math.min(1, 1 - sink * 0.55));
    return fadeOp * sinkOp;
  }

  private searchWidth(): number {
    // 16vp left + 42vp avatar + 10vp gap + 16vp right = 84vp reserved.
    return Math.max(120, this.viewportWidth - 84);
  }

  private searchX(): number {
    // Right-handed (0): after avatar (16 + 42 + 10 = 68); Left-handed (1): 16.
    return 16 + 52 * (1 - this.handPosition);
  }

  private resolvedHint(): string {
    const trimmed: string = this.searchHint.trim();
    return trimmed.length > 0 ? trimmed : '搜视频、番剧或 UP 主';
  }

  build() {
    Stack() {
      NativeGlassCapsuleSurface({
        surfaceHeight: ChromeSurfaceTokens.headerBarHeight,
        initialWidth: this.searchWidth(),
        explicitWidth: this.searchWidth(),
        clearSurface: true,
      })
      Row() {
        Image($r('app.media.ic_search'))
          .width(17)
          .height(17)
          .renderMode(ImageRenderMode.Template)
          .fillColor(this.isDark ? '#E2E8F0' : '#334155')
          .opacity(0.82)
          .margin({ right: 8 })
        Text(this.resolvedHint())
          .fontSize(14.5)
          .fontWeight(FontWeight.Normal)
          .letterSpacing(0.15)
          .fontColor(this.isDark ? '#DCE3EE' : '#334155')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Row()
          .width(0.8)
          .height(16)
          .borderRadius(0.4)
          .backgroundColor(this.isDark ? '#3DFFFFFF' : '#2B0F172A')
          .margin({ left: 10, right: 12 })
        Text('搜索')
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.isDark ? '#F5F7FA' : '#0F172A')
      }
      .width('100%')
      .height('100%')
      .padding({ left: 14, right: 16 })
      .alignItems(VerticalAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    }
    .width(this.searchWidth())
    .height(ChromeSurfaceTokens.headerBarHeight)
    .borderRadius(ChromeSurfaceTokens.headerBarHeight / 2)
    .position({ x: this.searchX(), y: this.statusBarInset + 8 })
    .translate({ y: -52 * this.clampedFade() })
    .opacity(this.effectiveOpacity())
    .hitTestBehavior(this.clampedFade() >= 0.65 ? HitTestMode.None : HitTestMode.Default)
    .stateStyles({
      pressed: {
        .scale(this.reduceMotion ? { x: 1, y: 1 } : { x: 0.975, y: 0.975 })
      },
      normal: {
        .scale({ x: 1, y: 1 })
      },
    })
    .animation({
      duration: this.reduceMotion ? 0 : 120,
      curve: this.reduceMotion ? Curve.Linear : Curve.Friction,
    })
    .accessibilityText('搜索：' + this.resolvedHint())
    .id('native-home-search-entry')
    .onClick(() => {
      ChromeActionCallbacks.onSearchTap();
    })
  }
}

/** Floating FrostedGlass sub-tabs capsule positioned directly at its pill bounds. */
@Component
export struct NativeFloatingSubTabsPill {
  @Prop viewportWidth: number = 390;
  @StorageProp(CHROME_KEY_STATUS_BAR_INSET) statusBarInset: number = 0;
  @StorageProp(CHROME_KEY_IS_DARK) isDark: boolean = false;
  @StorageProp(CHROME_KEY_ACCENT_COLOR) accent: string = '#FB7299';
  @StorageProp(CHROME_KEY_HEADER_FADE) fade: number = 0;
  @StorageProp(CHROME_KEY_SINK_PROGRESS) sinkProgress: number = 0;
  @StorageProp(CHROME_KEY_SHOW_HOME_HEADER) showHomeHeader: boolean = true;
  @StorageProp(CHROME_KEY_REDUCE_MOTION) reduceMotion: boolean = false;
  @StorageProp(CHROME_KEY_IS_LEFT_HANDED) @Watch('onHandednessChanged') isLeftHanded: boolean = false;
  @StorageProp(CHROME_KEY_HOME_TABS_JSON) @Watch('onTabsJsonChanged') homeTabsJson: string = DEFAULT_HOME_TABS_JSON;
  @StorageProp(CHROME_KEY_HOME_TAB_INDEX) @Watch('onActiveTabChanged') homeTabIndex: number = 1;
  @StorageProp(CHROME_KEY_HOME_TAB_POSITION) homeTabPosition: number = 1;

  @State tabs: Array<string> = parseHomeTabs(DEFAULT_HOME_TABS_JSON);
  @State handPosition: number = 0;
  private readonly tabsScroller: Scroller = new Scroller();
  private readonly tabItemWidth: number = 56;
  private readonly tabItemGap: number = 2;

  aboutToAppear(): void {
    this.tabs = parseHomeTabs(this.homeTabsJson);
    this.handPosition = this.isLeftHanded ? 1 : 0;
    setTimeout(() => {
      this.scrollTabIntoView(this.homeTabIndex, false);
    }, 60);
  }

  private onTabsJsonChanged(): void {
    this.tabs = parseHomeTabs(this.homeTabsJson);
  }

  private onHandednessChanged(): void {
    const next: number = this.isLeftHanded ? 1 : 0;
    try {
      this.getUIContext().animateTo({
        duration: this.reduceMotion ? 0 : 320,
        curve: this.reduceMotion ? Curve.Linear : Curve.EaseInOut,
      }, () => {
        this.handPosition = next;
      });
    } catch (_) {
      this.handPosition = next;
    }
  }

  private onActiveTabChanged(): void {
    this.scrollTabIntoView(this.homeTabIndex, !this.reduceMotion);
  }

  private scrollTabIntoView(index: number, animated: boolean): void {
    if (index < 0 || index >= this.tabs.length) return;
    const capsuleW: number = this.subTabsCapsuleWidth();
    const contentW: number = this.idealTabsContentWidth();
    if (contentW <= capsuleW) return;
    const stride: number = this.tabItemWidth + this.tabItemGap;
    const itemCenter: number = 3 + index * stride + this.tabItemWidth / 2;
    const targetOffset: number = Math.max(0, Math.min(contentW - capsuleW, itemCenter - capsuleW / 2));
    try {
      this.tabsScroller.scrollTo({
        xOffset: targetOffset,
        yOffset: 0,
        animation: animated ? { duration: 220, curve: Curve.Friction } : false,
      });
    } catch (_) {}
  }

  private clampedFade(): number {
    return this.showHomeHeader ? Math.min(1, Math.max(0, this.fade)) : 0;
  }

  private leftPadding(): number {
    const avatarClearance: number = this.showHomeHeader ? 52 * this.clampedFade() : 0;
    return 16 + avatarClearance * (1 - this.handPosition);
  }

  private rightPadding(): number {
    const avatarClearance: number = this.showHomeHeader ? 52 * this.clampedFade() : 0;
    return 16 + avatarClearance * this.handPosition;
  }

  private idealTabsContentWidth(): number {
    const count: number = this.tabs.length;
    if (count <= 0) return 56;
    return count * this.tabItemWidth + Math.max(0, count - 1) * this.tabItemGap + 6;
  }

  private maxCapsuleWidth(): number {
    const bellReserve: number = this.showHomeHeader ? 44 : 0;
    const available: number = this.viewportWidth - this.leftPadding() - this.rightPadding() - bellReserve;
    return Math.max(56, available);
  }

  private subTabsCapsuleWidth(): number {
    return Math.min(this.maxCapsuleWidth(), this.idealTabsContentWidth());
  }

  private isScrollable(): boolean {
    return this.idealTabsContentWidth() > this.subTabsCapsuleWidth() + 1;
  }

  private topY(): number {
    return this.showHomeHeader
      ? (this.statusBarInset + 11 + 47 * (1 - this.clampedFade()))
      : (this.statusBarInset + 8);
  }

  private headerOpacity(): number {
    const sink: number = Math.min(1, Math.max(0, this.sinkProgress));
    return Math.max(0, Math.min(1, 1 - sink * 0.55));
  }

  private visualTabIndex(): number {
    if (this.tabs.length <= 0) return 0;
    const pos: number = Number.isFinite(this.homeTabPosition) ? this.homeTabPosition : this.homeTabIndex;
    return Math.max(0, Math.min(this.tabs.length - 1, Math.round(pos)));
  }

  private tabEmphasis(index: number): number {
    const pos: number = Number.isFinite(this.homeTabPosition) ? this.homeTabPosition : this.homeTabIndex;
    return Math.max(0, Math.min(1, 1 - Math.abs(pos - index)));
  }

  @Builder
  SubTabPill(label: string, index: number) {
    Column({ space: 2 }) {
      Text(label)
        .fontSize(14.5)
        .lineHeight(16.5)
        .fontWeight(this.visualTabIndex() === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.visualTabIndex() === index
          ? ChromeSurfaceTokens.titleColor(this.isDark)
          : ChromeSurfaceTokens.secondaryTextColor(this.isDark))
        .maxLines(1)
        .scale({
          x: this.reduceMotion ? 1 : (1 + 0.03 * this.tabEmphasis(index)),
          y: this.reduceMotion ? 1 : (1 + 0.03 * this.tabEmphasis(index)),
        })
      Row()
        .width(16 * this.tabEmphasis(index))
        .height(2.5)
        .borderRadius(1.25)
        .backgroundColor(this.accent)
        .opacity(this.tabEmphasis(index))
        .shadow(this.tabEmphasis(index) > 0.25 ? {
          radius: 4,
          color: chromeColorWithAlpha(this.accent, this.isDark ? '66' : '4D'),
          offsetX: 0,
          offsetY: 1,
        } : { radius: 0, color: Color.Transparent })
    }
    .width(this.tabItemWidth)
    .height(30)
    .borderRadius(ChromeSurfaceTokens.radiusPill)
    .backgroundColor(this.visualTabIndex() === index
      ? ChromeSurfaceTokens.accentTint(this.accent, this.isDark)
      : Color.Transparent)
    .border({
      width: this.visualTabIndex() === index ? 0.6 : 0,
      color: ChromeSurfaceTokens.accentBorder(this.accent, this.isDark),
    })
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .stateStyles({
      pressed: {
        .scale(this.reduceMotion ? { x: 1, y: 1 } : { x: 0.93, y: 0.93 })
        .opacity(0.8)
      },
      normal: {
        .scale({ x: 1, y: 1 })
        .opacity(1)
      },
    })
    .animation({
      duration: this.reduceMotion ? 0 : 120,
      curve: this.reduceMotion ? Curve.Linear : Curve.Friction,
    })
    .id('native-subtab-' + String(index))
    .accessibilityText(label)
    .onClick(() => {
      ChromeActionCallbacks.onSubTabTap(index);
    })
  }

  build() {
    if (this.tabs.length > 1) {
      Stack({ alignContent: Alignment.Center }) {
        NativeGlassCapsuleSurface({
          surfaceHeight: ChromeSurfaceTokens.subTabsHeight,
          initialWidth: this.subTabsCapsuleWidth(),
          explicitWidth: this.subTabsCapsuleWidth(),
          clearSurface: true,
        })
        Scroll(this.tabsScroller) {
          Row({ space: this.tabItemGap }) {
            ForEach(this.tabs, (label: string, index: number) => {
              this.SubTabPill(label, index)
            }, (label: string, index: number): string => String(index) + ':' + label)
          }
          .height(ChromeSurfaceTokens.subTabsHeight)
          .padding({ left: 3, right: this.isScrollable() ? 14 : 3 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height(ChromeSurfaceTokens.subTabsHeight)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .fadingEdge(this.isScrollable(), { fadingEdgeLength: LengthMetrics.vp(18) })
        .borderRadius(ChromeSurfaceTokens.subTabsHeight / 2)
        .clip(true)
      }
      .width(this.subTabsCapsuleWidth())
      .height(ChromeSurfaceTokens.subTabsHeight)
      .borderRadius(ChromeSurfaceTokens.radiusPill)
      .position({ x: this.leftPadding(), y: this.topY() })
      .opacity(this.headerOpacity())
      .hitTestBehavior(HitTestMode.Default)
    }
  }
}

/** Floating circular FrostedGlass message bell button positioned at its 36x36vp bounds. */
@Component
export struct NativeHeaderMessagePill {
  @Prop viewportWidth: number = 390;
  @StorageProp(CHROME_KEY_STATUS_BAR_INSET) statusBarInset: number = 0;
  @StorageProp(CHROME_KEY_IS_DARK) isDark: boolean = false;
  @StorageProp(CHROME_KEY_ACCENT_COLOR) accent: string = '#FB7299';
  @StorageProp(CHROME_KEY_UNREAD_COUNT) unreadCount: number = 0;
  @StorageProp(CHROME_KEY_HEADER_FADE) fade: number = 0;
  @StorageProp(CHROME_KEY_SINK_PROGRESS) sinkProgress: number = 0;
  @StorageProp(CHROME_KEY_REDUCE_MOTION) reduceMotion: boolean = false;
  @StorageProp(CHROME_KEY_IS_LEFT_HANDED) @Watch('onHandednessChanged') isLeftHanded: boolean = false;
  @State handPosition: number = 0;
  private readonly buttonSize: number = 36;

  aboutToAppear(): void {
    this.handPosition = this.isLeftHanded ? 1 : 0;
  }

  private onHandednessChanged(): void {
    const next: number = this.isLeftHanded ? 1 : 0;
    try {
      this.getUIContext().animateTo({
        duration: this.reduceMotion ? 0 : 320,
        curve: this.reduceMotion ? Curve.Linear : Curve.EaseInOut,
      }, () => {
        this.handPosition = next;
      });
    } catch (_) {
      this.handPosition = next;
    }
  }

  private clampedFade(): number {
    return Math.min(1, Math.max(0, this.fade));
  }

  private buttonX(): number {
    const rightPadding: number = 16 + 52 * this.clampedFade() * this.handPosition;
    return Math.max(16, this.viewportWidth - rightPadding - this.buttonSize);
  }

  private buttonY(): number {
    return this.statusBarInset + 11 + 47 * (1 - this.clampedFade());
  }

  private headerOpacity(): number {
    const sink: number = Math.min(1, Math.max(0, this.sinkProgress));
    return Math.max(0, Math.min(1, 1 - sink * 0.55));
  }

  build() {
    Stack() {
      Stack() {
        NativeGlassCapsuleSurface({
          surfaceHeight: this.buttonSize,
          initialWidth: this.buttonSize,
          explicitWidth: this.buttonSize,
          clearSurface: true,
        })
        Image($r('app.media.ic_notify_bell'))
          .width(18.5)
          .height(18.5)
          .renderMode(ImageRenderMode.Template)
          .fillColor(this.unreadCount > 0 ? this.accent : (this.isDark ? '#E8EDF5' : '#1E293B'))
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
      .height('100%')
      .borderRadius(this.buttonSize / 2)

      if (this.unreadCount > 0) {
        Text(this.unreadCount > 99 ? '99+' : String(this.unreadCount))
          .fontSize(9)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .textAlign(TextAlign.Center)
          .constraintSize({ minWidth: 16, minHeight: 16 })
          .backgroundColor(ChromeSurfaceTokens.danger)
          .padding({ left: 4.5, right: 4.5, top: 1, bottom: 1 })
          .borderRadius(ChromeSurfaceTokens.radiusPill)
          .border({ width: 1.5, color: this.isDark ? '#16171B' : '#FFFFFF' })
          .shadow({
            radius: 6,
            color: chromeColorWithAlpha(ChromeSurfaceTokens.danger, this.isDark ? '7A' : '55'),
            offsetX: 0,
            offsetY: 1,
          })
          .position({ right: -3, top: -3 })
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width(this.buttonSize)
    .height(this.buttonSize)
    .borderRadius(this.buttonSize / 2)
    .clip(false)
    .position({ x: this.buttonX(), y: this.buttonY() })
    .opacity(this.headerOpacity())
    .hitTestBehavior(HitTestMode.Default)
    .stateStyles({
      pressed: {
        .scale(this.reduceMotion ? { x: 1, y: 1 } : { x: 0.9, y: 0.9 })
        .opacity(0.84)
      },
      normal: {
        .scale({ x: 1, y: 1 })
        .opacity(this.headerOpacity())
      },
    })
    .animation({
      duration: this.reduceMotion ? 0 : 120,
      curve: this.reduceMotion ? Curve.Linear : Curve.Friction,
    })
    .id('native-home-message-entry')
    .accessibilityText(this.unreadCount > 0 ? '消息，' + String(this.unreadCount) + ' 条未读' : '消息')
    .onClick(() => {
      ChromeActionCallbacks.onMessageTap();
    })
  }
}

/**
 * Centered floating HDS bottom dock (`DockNavigation` from `biliharmony@5a045bc`
 * `Index.ets`) positioned strictly to its pill bounds so touches outside the
 * dock pass directly into `FlutterPage`.
 */
@Component
export struct NativeFloatingDockPill {
  @Prop viewportWidth: number = 390;
  @Prop viewportHeight: number = 840;
  @StorageProp(CHROME_KEY_IS_DARK) isDark: boolean = false;
  @StorageProp(CHROME_KEY_ACCENT_COLOR) accent: string = '#FB7299';
  @StorageProp(CHROME_KEY_GLASS_ENABLED) glassOn: boolean = true;
  @StorageProp(CHROME_KEY_REDUCE_MOTION) reduceMotion: boolean = false;
  @StorageProp(CHROME_KEY_ACTIVE_SHELL_TAB) activeShellTab: number = 0;
  @StorageProp(CHROME_KEY_BOTTOM_INSET) bottomInset: number = 0;
  @StorageProp(CHROME_KEY_DOCK_HIDE_FRACTION) dockHideFraction: number = 0;
  @StorageProp(CHROME_KEY_SINK_PROGRESS) sinkProgress: number = 0;
  @StorageProp(CHROME_KEY_DOCK_ITEMS_JSON) @Watch('onDockItemsChanged') dockItemsJson: string = DEFAULT_DOCK_ITEMS_JSON;

  @State dockItems: Array<DockItemSpec> = parseDockItems(DEFAULT_DOCK_ITEMS_JSON);
  @State tabScale: Array<number> = [1, 1, 1, 1];
  private bounceTimer: number = -1;
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.disposed = false;
    this.dockItems = parseDockItems(this.dockItemsJson);
  }

  aboutToDisappear(): void {
    this.disposed = true;
    if (this.bounceTimer >= 0) {
      clearTimeout(this.bounceTimer);
      this.bounceTimer = -1;
    }
  }

  private onDockItemsChanged(): void {
    this.dockItems = parseDockItems(this.dockItemsJson);
  }

  private dockBarWidth(): number {
    const count: number = Math.max(2, this.dockItems.length);
    const maxW: number = count <= 2 ? 200 : 280;
    return Math.min(maxW, Math.max(160, this.viewportWidth - 32));
  }

  private dockX(): number {
    return Math.max(16, (this.viewportWidth - this.dockBarWidth()) / 2);
  }

  private dockY(): number {
    const bottomMargin: number = Math.max(16, this.bottomInset);
    return Math.max(0, this.viewportHeight - bottomMargin - ChromeSurfaceTokens.dockBarHeight);
  }

  private dockIcon(key: string, selected: boolean): Resource {
    if (key === 'dynamics') {
      return selected ? $r('app.media.ic_tab_dynamic_fill') : $r('app.media.ic_tab_dynamic');
    }
    if (key === 'mine') {
      return selected ? $r('app.media.ic_tab_mine_fill') : $r('app.media.ic_tab_mine');
    }
    return selected ? $r('app.media.ic_tab_home_fill') : $r('app.media.ic_tab_home');
  }

  private tapDockItem(index: number): void {
    if (index !== this.activeShellTab && !this.reduceMotion) {
      this.tabScale = this.tabScale.map((v: number, i: number) => (i === index ? 0.78 : v));
      const pending: number = index;
      if (this.bounceTimer >= 0) clearTimeout(this.bounceTimer);
      this.bounceTimer = setTimeout(() => {
        this.bounceTimer = -1;
        if (this.disposed) return;
        this.tabScale = this.tabScale.map((v: number, i: number) => (i === pending ? 1 : v));
      }, 30);
    }
    ChromeActionCallbacks.onDockTap(index);
  }

  private clampedHide(): number {
    return Math.min(1, Math.max(0, this.dockHideFraction));
  }

  private clampedSink(): number {
    return Math.min(1, Math.max(0, this.sinkProgress));
  }

  private dockOpacity(): number {
    return Math.max(0, Math.min(1, (1 - this.clampedHide()) * (1 - this.clampedSink())));
  }

  private dockTranslateY(): number {
    return this.clampedHide() * (ChromeSurfaceTokens.dockBarHeight + 36) + this.clampedSink() * 8;
  }

  @Builder
  DockTabBarItem(item: DockItemSpec, index: number) {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width('86%')
        .height(44)
        .borderRadius(ChromeSurfaceTokens.radiusPill)
        .backgroundColor(ChromeSurfaceTokens.accentTint(this.accent, this.isDark))
        .border({
          width: 0.75,
          color: ChromeSurfaceTokens.accentBorder(this.accent, this.isDark),
        })
        .shadow(this.activeShellTab === index ? {
          radius: 10,
          color: chromeColorWithAlpha(this.accent, this.isDark ? '33' : '1F'),
          offsetX: 0,
          offsetY: 2,
        } : { radius: 0, color: Color.Transparent })
        .opacity(this.activeShellTab === index ? 1 : 0)
        .scale(this.activeShellTab === index
          ? { x: 1, y: 1 }
          : (this.reduceMotion ? { x: 1, y: 1 } : { x: 0.86, y: 0.86 }))
        .animation({
          duration: this.reduceMotion ? 0 : 180,
          curve: this.reduceMotion ? Curve.Linear : Curve.Friction,
        })
        .hitTestBehavior(HitTestMode.None)

      Column({ space: 2 }) {
        Stack({ alignContent: Alignment.TopEnd }) {
          Image(this.dockIcon(item.key, this.activeShellTab === index))
            .width(23)
            .height(23)
            .renderMode(ImageRenderMode.Template)
            .fillColor(this.activeShellTab === index
              ? this.accent
              : (this.isDark ? '#9AA3B2' : '#525866'))
            .scale({
              x: this.tabScale[index] ?? 1,
              y: this.tabScale[index] ?? 1,
            })
            .animation({
              duration: this.reduceMotion ? 0 : 260,
              curve: this.reduceMotion ? Curve.Linear : curves.springMotion(0.32, 0.68),
            })
          if (item.badgeCount > 0) {
            Circle()
              .width(7)
              .height(7)
              .fill(ChromeSurfaceTokens.danger)
              .position({ right: -5, top: -2 })
          }
        }
        Text(item.label)
          .fontSize(10.5)
          .letterSpacing(0.2)
          .fontWeight(this.activeShellTab === index ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.activeShellTab === index
            ? (this.isDark ? '#F8FAFC' : '#111827')
            : (this.isDark ? '#9AA3B2' : '#525866'))
          .animation({
            duration: this.reduceMotion ? 0 : 180,
            curve: this.reduceMotion ? Curve.Linear : Curve.Friction,
          })
      }
      .justifyContent(FlexAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .stateStyles({
      pressed: {
        .scale(this.reduceMotion ? { x: 1, y: 1 } : { x: 0.93, y: 0.93 })
        .opacity(0.86)
      },
      normal: {
        .scale({ x: 1, y: 1 })
        .opacity(1)
      },
    })
    .animation({
      duration: this.reduceMotion ? 0 : 120,
      curve: this.reduceMotion ? Curve.Linear : Curve.Friction,
    })
    .id('native-dock-item-' + item.key)
    .accessibilityText(item.label)
    .onClick(() => {
      this.tapDockItem(index);
    })
  }

  build() {
    if (isImmersiveUiSupported()) {
      Stack({ alignContent: Alignment.Center }) {
        HdsTabs({ barPosition: BarPosition.End, index: this.activeShellTab }) {
          ForEach(this.dockItems, (item: DockItemSpec, index: number) => {
            TabContent() {}.tabBar(this.DockTabBarItem(item, index))
          }, (item: DockItemSpec, index: number): string => String(index) + ':' + item.key)
        }
        .width(this.dockBarWidth())
        .height(ChromeSurfaceTokens.dockBarHeight)
        .clip(false)
        .barHeight(ChromeSurfaceTokens.dockBarHeight)
        .divider({ mode: DividerMode.NONE })
        .barOverlap(true)
        .scrollable(false)
        .barFloatingStyle({
          barWidth: {
            smallWidth: this.dockBarWidth(),
            mediumWidth: this.dockBarWidth(),
            largeWidth: this.dockBarWidth(),
          },
          barSideMargin: 0,
          barBottomMargin: 0,
          gradientMask: { maskColor: Color.Transparent, maskHeight: 0 },
          systemMaterialEffect: {
            materialType: this.glassOn
              ? hdsMaterial.MaterialType.IMMERSIVE
              : hdsMaterial.MaterialType.NONE,
            materialLevel: hdsMaterial.MaterialLevel.EXQUISITE,
          },
        })
        .barBackgroundColor(this.glassOn
          ? Color.Transparent
          : ChromeSurfaceTokens.elevatedBg(this.isDark))

        Column()
          .width('100%')
          .height('100%')
          .borderRadius(ChromeSurfaceTokens.dockBarHeight / 2)
          .border({
            width: 0.75,
            color: this.glassOn
              ? ChromeSurfaceTokens.glassBorder(this.isDark)
              : ChromeSurfaceTokens.cardBorder(this.isDark),
          })
          .linearGradient(this.glassOn ? {
            direction: GradientDirection.Bottom,
            colors: this.isDark
              ? [['#16FFFFFF', 0.0], ['#00FFFFFF', 0.45]]
              : [['#38FFFFFF', 0.0], ['#00FFFFFF', 0.45]],
          } : {
            direction: GradientDirection.Bottom,
            colors: [['#00000000', 0.0], ['#00000000', 1.0]],
          })
          .hitTestBehavior(HitTestMode.None)
      }
      .width(this.dockBarWidth())
      .height(ChromeSurfaceTokens.dockBarHeight)
      .borderRadius(ChromeSurfaceTokens.dockBarHeight / 2)
      .shadow(ChromeSurfaceTokens.floatingShadow(this.isDark))
      .position({ x: this.dockX(), y: this.dockY() })
      .opacity(this.dockOpacity())
      .translate({ y: this.dockTranslateY() })
      .hitTestBehavior(this.clampedHide() >= 0.95 || this.clampedSink() >= 0.95
        ? HitTestMode.None
        : HitTestMode.Default)
      .id('native-floating-dock')
    }
  }
}
