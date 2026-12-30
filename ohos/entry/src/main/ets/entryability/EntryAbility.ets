import { FlutterAbility, FlutterEngine, MethodCall, MethodResult } from '@ohos/flutter_ohos';
import { GeneratedPluginRegistrant } from '../plugins/GeneratedPluginRegistrant';
import { BiliPlayerPlugin } from '../bili_plugins/BiliPlayerPlugin';
import { BiliDevicePlugin } from '../bili_plugins/BiliDevicePlugin';
import { BiliPipPlugin } from '../bili_plugins/BiliPipPlugin';
import { BiliAvMuxPlugin } from '../bili_plugins/BiliAvMuxPlugin';
import { BiliAvSessionPlugin } from '../bili_plugins/BiliAvSessionPlugin';
import { BiliVaultPlugin } from '../bili_plugins/BiliVaultPlugin';
import { BiliMediaExportPlugin } from '../bili_plugins/BiliMediaExportPlugin';

export default class EntryAbility extends FlutterAbility {
  configureFlutterEngine(flutterEngine: FlutterEngine): void {
    super.configureFlutterEngine(flutterEngine);
    // Register host plugins BEFORE GeneratedPluginRegistrant so a third-party
    // plugin throwing in onDetachedFromAbility() cannot skip host cleanup.
    flutterEngine.getPlugins()?.add(new BiliPlayerPlugin());
    flutterEngine.getPlugins()?.add(new BiliDevicePlugin());
    flutterEngine.getPlugins()?.add(new BiliPipPlugin());
    flutterEngine.getPlugins()?.add(new BiliAvMuxPlugin());
    flutterEngine.getPlugins()?.add(new BiliAvSessionPlugin());
    flutterEngine.getPlugins()?.add(new BiliVaultPlugin());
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
}
