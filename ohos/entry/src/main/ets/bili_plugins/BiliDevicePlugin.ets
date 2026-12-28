import {
  EventChannel,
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
import {
  EventSink,
  StreamHandler,
} from '@ohos/flutter_ohos/src/main/ets/plugin/common/EventChannel';
import { common } from '@kit.AbilityKit';
import { display, window } from '@kit.ArkUI';
import { audio } from '@kit.AudioKit';
import { batteryInfo, deviceInfo } from '@kit.BasicServicesKit';
import { connection } from '@kit.NetworkKit';
import { vibrator } from '@kit.SensorServiceKit';

class OrientationStreamHandler implements StreamHandler {
  private sink: EventSink | null = null;
  private changeCallback: ((id: number) => void) | null = null;

  onListen(_args: Object, events: EventSink): void {
    this.sink = events;
    this.emitCurrentOrientation();
    try {
      this.changeCallback = (_id: number): void => {
        this.emitCurrentOrientation();
      };
      display.on('change', this.changeCallback);
    } catch (_) {
      this.changeCallback = null;
    }
  }

  onCancel(_args: Object): void {
    if (this.changeCallback !== null) {
      try {
        display.off('change', this.changeCallback);
      } catch (_) {}
      this.changeCallback = null;
    }
    this.sink = null;
  }

  private emitCurrentOrientation(): void {
    const sink: EventSink | null = this.sink;
    if (sink === null) return;
    try {
      const ori: display.Orientation = display.getDefaultDisplaySync().orientation;
      let mapped: string = 'portraitUp';
      if (ori === display.Orientation.LANDSCAPE) {
        mapped = 'landscapeLeft';
      } else if (ori === display.Orientation.PORTRAIT_INVERTED) {
        mapped = 'portraitDown';
      } else if (ori === display.Orientation.LANDSCAPE_INVERTED) {
        mapped = 'landscapeRight';
      }
      const payload: Record<string, Object> = {
        'orientation': mapped,
        'isAutoRotate': true,
      };
      sink.success(payload);
    } catch (_) {}
  }
}

export class BiliDevicePlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private orientationChannel: EventChannel | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private brightness: number = 0.5;

  getUniqueClassName(): string {
    return 'BiliDevicePlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/device');
    this.methodChannel.setMethodCallHandler(this);
    this.orientationChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/orientation');
    this.orientationChannel.setStreamHandler(new OrientationStreamHandler());
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.methodChannel?.setMethodCallHandler(null);
    this.methodChannel = null;
    this.orientationChannel?.setStreamHandler(null);
    this.orientationChannel = null;
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityContext = binding.getAbility().context;
  }

  onDetachedFromAbility(): void {
    this.abilityContext = null;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    const method: string = call.method;
    if (method === 'getBrightness') {
      result.success(this.brightness);
      return;
    }
    if (method === 'setBrightness') {
      const value: number = typeof call.argument('brightness') === 'number'
        ? call.argument('brightness') as number
        : -1;
      this.brightness = value < 0 ? 0.5 : Math.max(0.01, Math.min(1.0, value));
      this.withWindow((win: window.Window): void => {
        win.setWindowBrightness(value < 0 ? -1 : this.brightness).catch((): void => {});
      });
      result.success(null);
      return;
    }
    if (method === 'getVolume') {
      this.readVolume().then((v: number): void => result.success(v)).catch((): void => result.success(0.5));
      return;
    }
    if (method === 'setVolume') {
      // OHOS restricts direct system stream volume writes to system apps; ack cleanly.
      result.success(null);
      return;
    }
    if (method === 'setOrientation') {
      const mode: string = typeof call.argument('orientation') === 'string'
        ? call.argument('orientation') as string
        : 'auto';
      const orientation: window.Orientation = mode === 'portrait'
        ? window.Orientation.PORTRAIT
        : mode === 'landscapeLeft'
          ? window.Orientation.LANDSCAPE
          : mode === 'landscapeRight'
            ? window.Orientation.LANDSCAPE_INVERTED
            : mode === 'sensorLandscape'
              ? window.Orientation.AUTO_ROTATION_LANDSCAPE
              : window.Orientation.AUTO_ROTATION;
      this.withWindow((win: window.Window): void => {
        win.setPreferredOrientation(orientation).catch((): void => {});
      });
      result.success(null);
      return;
    }
    if (method === 'setSystemBarsVisible') {
      const visible: boolean = call.argument('visible') !== false;
      this.withWindow((win: window.Window): void => {
        win.setWindowSystemBarEnable(visible ? ['status', 'navigation'] : []).catch((): void => {});
      });
      result.success(null);
      return;
    }
    if (method === 'setImmersiveStyle') {
      const statusLight: boolean = call.argument('statusLight') === true;
      const navLight: boolean = call.argument('navLight') === true;
      this.withWindow((win: window.Window): void => {
        win.setWindowSystemBarProperties({
          statusBarContentColor: statusLight ? '#FFFFFF' : '#000000',
          navigationBarContentColor: navLight ? '#FFFFFF' : '#000000',
        }).catch((): void => {});
      });
      result.success(null);
      return;
    }
    if (method === 'setKeepScreenOn') {
      const on: boolean = call.argument('on') === true;
      this.withWindow((win: window.Window): void => {
        win.setWindowKeepScreenOn(on).catch((): void => {});
      });
      result.success(null);
      return;
    }
    if (method === 'getDeviceStatus') {
      let netType: string = 'none';
      try {
        const netHandle: connection.NetHandle = connection.getDefaultNetSync();
        if (netHandle.netId > 0) {
          const caps: connection.NetCapabilities = connection.getNetCapabilitiesSync(netHandle);
          const types: Array<connection.NetBearType> = caps.bearerTypes;
          if (types.includes(connection.NetBearType.BEARER_WIFI)) netType = 'wifi';
          else if (types.includes(connection.NetBearType.BEARER_CELLULAR)) netType = 'mobile';
          else netType = 'other';
        }
      } catch (_) {}
      const status: Record<string, Object> = {
        'batteryLevel': batteryInfo.batterySOC,
        'charging': batteryInfo.chargingStatus === batteryInfo.BatteryChargeState.ENABLE ||
          batteryInfo.chargingStatus === batteryInfo.BatteryChargeState.FULL,
        'network': netType,
      };
      result.success(status);
      return;
    }
    if (method === 'getDeviceInfo') {
      const info: Record<string, Object> = {
        'brand': deviceInfo.brand,
        'model': deviceInfo.productModel,
        'osVersion': deviceInfo.osFullName,
        'abi': deviceInfo.abiList,
      };
      result.success(info);
      return;
    }
    if (method === 'haptic') {
      try {
        vibrator.startVibration(
          { type: 'time', duration: 12 },
          { id: 0, usage: 'touch' },
        ).catch((): void => {});
      } catch (_) {}
      result.success(null);
      return;
    }
    result.notImplemented();
  }

  private withWindow(action: (win: window.Window) => void): void {
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null) return;
    window.getLastWindow(ctx).then((win: window.Window): void => {
      action(win);
    }).catch((): void => {});
  }

  private async readVolume(): Promise<number> {
    const manager: audio.AudioVolumeManager = audio.getAudioManager().getVolumeManager();
    const group: audio.AudioVolumeGroupManager = await manager.getVolumeGroupManager(audio.DEFAULT_VOLUME_GROUP_ID);
    const cur: number = await group.getVolume(audio.AudioVolumeType.MEDIA);
    const max: number = await group.getMaxVolume(audio.AudioVolumeType.MEDIA);
    return max > 0 ? Math.max(0, Math.min(1, cur / max)) : 0.5;
  }
}
