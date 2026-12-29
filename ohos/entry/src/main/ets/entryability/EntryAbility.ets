import { AbilityConstant, Want } from '@kit.AbilityKit';
import { FlutterAbility, FlutterEngine, MethodCall, MethodResult } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { BiliPlayerPlugin } from '../bili_plugins/BiliPlayerPlugin';
import { BiliDevicePlugin } from '../bili_plugins/BiliDevicePlugin';
import { BiliPipPlugin } from '../bili_plugins/BiliPipPlugin';
import { BiliAvMuxPlugin } from '../bili_plugins/BiliAvMuxPlugin';
import { BiliAvSessionPlugin } from '../bili_plugins/BiliAvSessionPlugin';
import { BiliVaultPlugin } from '../bili_plugins/BiliVaultPlugin';
import { BiliMediaExportPlugin } from '../bili_plugins/BiliMediaExportPlugin';
import { BiliWidgetPlugin } from '../bili_plugins/BiliWidgetPlugin';
import {
  FOLLOW_FEED_ACTION,
  FOLLOW_LOGIN_ACTION,
  FOLLOW_REFRESH_ACTION,
  FOLLOW_VIDEO_ACTION,
  FollowCardRoute,
} from '../widget/FollowUpdatesData';

export default class EntryAbility extends FlutterAbility {
  private readonly widgetPlugin: BiliWidgetPlugin = new BiliWidgetPlugin();

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    super.onCreate(want, launchParam);
    this.handleCardDeepLink(want);
  }

  onNewWant(want: Want, launchParams: AbilityConstant.LaunchParam): void {
    super.onNewWant(want, launchParams);
    this.handleCardDeepLink(want);
  }

  configureFlutterEngine(flutterEngine: FlutterEngine): void {
    super.configureFlutterEngine(flutterEngine);
    GeneratedPluginRegistrant.registerWith(flutterEngine);
    flutterEngine.getPlugins()?.add(new BiliPlayerPlugin());
    flutterEngine.getPlugins()?.add(new BiliDevicePlugin());
    flutterEngine.getPlugins()?.add(new BiliPipPlugin());
    flutterEngine.getPlugins()?.add(new BiliAvMuxPlugin());
    flutterEngine.getPlugins()?.add(new BiliAvSessionPlugin());
    flutterEngine.getPlugins()?.add(new BiliVaultPlugin());
    flutterEngine.getPlugins()?.add(new BiliMediaExportPlugin());
    flutterEngine.getPlugins()?.add(this.widgetPlugin);
    // Disable flutter_ohos's release-mode auto-DPR shrink on RenderFlex overflow
    // (`flutter/displaymetrics`), which shrinks the whole UI when collapsing the video header.
    flutterEngine.getDisplayMetricsChannel()?.channel.setMethodCallHandler({
      onMethodCall(_call: MethodCall, result: MethodResult): void {
        result.success(false);
      }
    });
  }

  private handleCardDeepLink(want: Want): void {
    const params: Record<string, Object> | undefined = want.parameters;
    if (params === undefined) return;

    let cardParams: Record<string, Object> | null = null;
    if (typeof params['params'] === 'string') {
      try {
        cardParams = JSON.parse(params['params'] as string) as Record<string, Object>;
      } catch (_) {
        cardParams = null;
      }
    }
    const source: Record<string, Object> = cardParams ?? params;
    const rawAction: Object | undefined = source['cardAction'];
    if (
      rawAction !== FOLLOW_VIDEO_ACTION &&
      rawAction !== FOLLOW_FEED_ACTION &&
      rawAction !== FOLLOW_LOGIN_ACTION &&
      rawAction !== FOLLOW_REFRESH_ACTION
    ) {
      return;
    }

    const rawBvid: string = String(source['bvid'] ?? '');
    const rawAid: number = Number(source['aid'] ?? 0);
    const route: FollowCardRoute = {
      action: rawAction as string,
      bvid: /^BV[0-9A-Za-z]{10}$/.test(rawBvid) ? rawBvid : '',
      aid: Number.isSafeInteger(rawAid) && rawAid > 0 ? rawAid : 0,
    };
    if (route.action === FOLLOW_VIDEO_ACTION && route.bvid.length === 0 && route.aid <= 0) {
      return;
    }
    this.widgetPlugin.dispatchCardRoute(route);
  }
}
