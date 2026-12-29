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
import { batteryInfo, deviceInfo, settings } from '@kit.BasicServicesKit';
import { connection } from '@kit.NetworkKit';
import { sensor, vibrator } from '@kit.SensorServiceKit';

class OrientationStreamHandler implements StreamHandler {
  private sink: EventSink | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private gravityCallback: ((data: sensor.GravityResponse) => void) | null = null;
  private checkIsAutoRotate: boolean = false;
  private angleDegrees: number = 30;
  private lastEmitted: string | null = null;
  private pendingOrientation: string | null = null;
  private pendingCount: number = 0;

  setAbilityContext(ctx: common.UIAbilityContext | null): void {
    this.abilityContext = ctx;
  }

  onListen(args: Object, events: EventSink): void {
    this.stopSensor();
    this.sink = events;
    this.parseArgs(args);
    this.lastEmitted = this.readInitialDisplayOrientation();
    this.pendingOrientation = null;
    this.pendingCount = 0;

    try {
      this.gravityCallback = (data: sensor.GravityResponse): void => {
        this.handleGravity(data);
      };
      sensor.on(sensor.SensorId.GRAVITY, this.gravityCallback, { interval: 200000000 });
    } catch (_) {
      this.gravityCallback = null;
    }
  }

  onCancel(_args: Object): void {
    this.stopSensor();
    this.sink = null;
    this.lastEmitted = null;
    this.pendingOrientation = null;
    this.pendingCount = 0;
  }

  stop(): void {
    this.stopSensor();
    this.sink = null;
    this.abilityContext = null;
  }

  private stopSensor(): void {
    if (this.gravityCallback !== null) {
      try {
        sensor.off(sensor.SensorId.GRAVITY, this.gravityCallback);
      } catch (_) {}
      this.gravityCallback = null;
    }
  }

  private parseArgs(args: Object): void {
    this.checkIsAutoRotate = false;
    this.angleDegrees = 30;
    if (args === null || args === undefined) return;
    let rawCheck: Object | undefined = undefined;
    let rawAngle: Object | undefined = undefined;
    if (args instanceof Map) {
      const m: Map<Object, Object> = args as Map<Object, Object>;
      rawCheck = m.get('checkIsAutoRotate');
      rawAngle = m.get('angleDegrees');
    } else if (typeof args === 'object') {
      const rec: Record<string, Object> = args as Record<string, Object>;
      rawCheck = rec['checkIsAutoRotate'];
      rawAngle = rec['angleDegrees'];
    }
    if (typeof rawCheck === 'boolean') {
      this.checkIsAutoRotate = rawCheck;
    }
    if (typeof rawAngle === 'number' && Number.isFinite(rawAngle)) {
      this.angleDegrees = Math.max(10, Math.min(44, Math.round(rawAngle)));
    }
  }

  private readInitialDisplayOrientation(): string {
    try {
      // HarmonyOS display.Orientation: LANDSCAPE=1 (90° CW -> landscapeRight),
      // LANDSCAPE_INVERTED=3 (270° / 90° CCW -> landscapeLeft).
      const ori: display.Orientation = display.getDefaultDisplaySync().orientation;
      if (ori === display.Orientation.LANDSCAPE) {
        return 'landscapeRight';
      }
      if (ori === display.Orientation.PORTRAIT_INVERTED) {
        return 'portraitDown';
      }
      if (ori === display.Orientation.LANDSCAPE_INVERTED) {
        return 'landscapeLeft';
      }
    } catch (_) {}
    return 'portraitUp';
  }

  private isSystemAutoRotateEnabled(): boolean {
    if (!this.checkIsAutoRotate) return true;
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null) return true;
    try {
      const val: string = settings.getValueSync(
        ctx,
        settings.general.ACCELEROMETER_ROTATION_STATUS,
        '1',
      );
      return val !== '0';
    } catch (_) {
      return true;
    }
  }

  private handleGravity(data: sensor.GravityResponse): void {
    const sink: EventSink | null = this.sink;
    if (sink === null) return;
    const x: number = data.x;
    const y: number = data.y;
    const z: number = data.z;
    // Ignore when device is nearly flat (gravity dominated by Z axis).
    if ((x * x + y * y) * 3 < z * z) {
      this.pendingOrientation = null;
      this.pendingCount = 0;
      return;
    }

    // Standard OpenHarmony / Android OrientationEventListener mapping:
    // 0° = portraitUp, 90° = landscapeRight (CW), 180° = portraitDown, 270° = landscapeLeft (CCW).
    const rad: number = Math.atan2(y, -x);
    const deg: number = Math.round(rad * (180 / Math.PI));
    const deviceDegree: number = ((90 - deg) % 360 + 360) % 360;

    const angle: number = this.angleDegrees;
    let candidate: string | null = null;
    if (deviceDegree <= angle || deviceDegree >= 360 - angle) {
      candidate = 'portraitUp';
    } else if (deviceDegree >= 90 - angle && deviceDegree <= 90 + angle) {
      candidate = 'landscapeRight';
    } else if (deviceDegree >= 180 - angle && deviceDegree <= 180 + angle) {
      candidate = 'portraitDown';
    } else if (deviceDegree >= 270 - angle && deviceDegree <= 270 + angle) {
      candidate = 'landscapeLeft';
    }

    if (candidate === null || candidate === this.lastEmitted) {
      this.pendingOrientation = null;
      this.pendingCount = 0;
      return;
    }

    if (candidate === this.pendingOrientation) {
      this.pendingCount++;
    } else {
      this.pendingOrientation = candidate;
      this.pendingCount = 1;
    }
    if (this.pendingCount < 2) return;

    this.lastEmitted = candidate;
    this.pendingOrientation = null;
    this.pendingCount = 0;

    const payload: Record<string, Object> = {
      'orientation': candidate,
      'isAutoRotate': this.isSystemAutoRotateEnabled(),
    };
    sink.success(payload);
  }
}

function readCutoutInsetsPx(win: window.Window): Record<string, Object> {
  let left: number = 0;
  let top: number = 0;
  let right: number = 0;
  let bottom: number = 0;
  try {
    const cutout: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
    const props: window.WindowProperties = win.getWindowProperties();
    const winW: number = props.windowRect.width;
    const winH: number = props.windowRect.height;
    const maxW: number = winW > 0 ? Math.floor(winW / 3) : 600;
    const maxH: number = winH > 0 ? Math.floor(winH / 3) : 600;

    if (cutout.leftRect.width > 0) {
      const extent: number = cutout.leftRect.left + cutout.leftRect.width;
      left = Math.max(0, Math.min(maxW, extent));
    }
    if (cutout.topRect.height > 0) {
      const extent: number = cutout.topRect.top + cutout.topRect.height;
      top = Math.max(0, Math.min(maxH, extent));
    }
    if (cutout.rightRect.width > 0) {
      const extent: number = winW > 0
        ? Math.max(cutout.rightRect.width, winW - cutout.rightRect.left)
        : cutout.rightRect.width;
      right = Math.max(0, Math.min(maxW, extent));
    }
    if (cutout.bottomRect.height > 0) {
      const extent: number = winH > 0
        ? Math.max(cutout.bottomRect.height, winH - cutout.bottomRect.top)
        : cutout.bottomRect.height;
      bottom = Math.max(0, Math.min(maxH, extent));
    }
  } catch (_) {}
  const payload: Record<string, Object> = {
    'left': left,
    'top': top,
    'right': right,
    'bottom': bottom,
  };
  return payload;
}

class CutoutStreamHandler implements StreamHandler {
  private sink: EventSink | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private attachedWin: window.Window | null = null;
  private avoidAreaCb: ((data: window.AvoidAreaOptions) => void) | null = null;
  private windowSizeCb: ((_size: window.Size) => void) | null = null;
  private lastKey: string = '';

  setAbilityContext(ctx: common.UIAbilityContext | null): void {
    if (this.abilityContext === ctx) return;
    this.detachListeners();
    this.abilityContext = ctx;
    if (this.sink !== null && ctx !== null) {
      this.attachListeners();
    }
  }

  onListen(_args: Object, events: EventSink): void {
    this.sink = events;
    this.lastKey = '';
    if (this.abilityContext !== null) {
      this.attachListeners();
    }
  }

  onCancel(_args: Object): void {
    this.detachListeners();
    this.sink = null;
    this.lastKey = '';
  }

  private emitFromWindow(win: window.Window): void {
    const sink: EventSink | null = this.sink;
    if (sink === null) return;
    const payload: Record<string, Object> = readCutoutInsetsPx(win);
    const key: string = `${payload['left']}_${payload['top']}_${payload['right']}_${payload['bottom']}`;
    if (key === this.lastKey) return;
    this.lastKey = key;
    sink.success(payload);
  }

  private attachListeners(): void {
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null || this.sink === null) return;
    window.getLastWindow(ctx).then((win: window.Window): void => {
      if (this.sink === null || this.abilityContext !== ctx) return;
      this.detachListeners();
      this.attachedWin = win;
      this.emitFromWindow(win);

      this.avoidAreaCb = (data: window.AvoidAreaOptions): void => {
        if (data.type === window.AvoidAreaType.TYPE_CUTOUT ||
          data.type === window.AvoidAreaType.TYPE_SYSTEM) {
          this.emitFromWindow(win);
        }
      };
      this.windowSizeCb = (_size: window.Size): void => {
        this.emitFromWindow(win);
      };

      try {
        win.on('avoidAreaChange', this.avoidAreaCb);
      } catch (_) {}
      try {
        win.on('windowSizeChange', this.windowSizeCb);
      } catch (_) {}
    }).catch((): void => {});
  }

  private detachListeners(): void {
    const win: window.Window | null = this.attachedWin;
    if (win !== null) {
      if (this.avoidAreaCb !== null) {
        try { win.off('avoidAreaChange', this.avoidAreaCb); } catch (_) {}
      }
      if (this.windowSizeCb !== null) {
        try { win.off('windowSizeChange', this.windowSizeCb); } catch (_) {}
      }
    }
    this.attachedWin = null;
    this.avoidAreaCb = null;
    this.windowSizeCb = null;
  }
}

export class BiliDevicePlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private orientationChannel: EventChannel | null = null;
  private cutoutChannel: EventChannel | null = null;
  private orientationHandler: OrientationStreamHandler = new OrientationStreamHandler();
  private cutoutHandler: CutoutStreamHandler = new CutoutStreamHandler();
  private abilityContext: common.UIAbilityContext | null = null;
  private brightness: number = 0.5;

  getUniqueClassName(): string {
    return 'BiliDevicePlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/device');
    this.methodChannel.setMethodCallHandler(this);
    this.orientationChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/orientation');
    this.orientationChannel.setStreamHandler(this.orientationHandler);
    this.cutoutChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/cutout');
    this.cutoutChannel.setStreamHandler(this.cutoutHandler);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.methodChannel?.setMethodCallHandler(null);
    this.methodChannel = null;
    this.orientationChannel?.setStreamHandler(null);
    this.orientationChannel = null;
    this.orientationHandler.stop();
    this.cutoutChannel?.setStreamHandler(null);
    this.cutoutChannel = null;
    this.cutoutHandler.setAbilityContext(null);
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityContext = binding.getAbility().context;
    this.orientationHandler.setAbilityContext(this.abilityContext);
    this.cutoutHandler.setAbilityContext(this.abilityContext);
  }

  onDetachedFromAbility(): void {
    this.abilityContext = null;
    this.orientationHandler.setAbilityContext(null);
    this.cutoutHandler.setAbilityContext(null);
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
    if (method === 'getCutoutInsets') {
      const ctx: common.UIAbilityContext | null = this.abilityContext;
      if (ctx === null) {
        const empty: Record<string, Object> = { 'left': 0, 'top': 0, 'right': 0, 'bottom': 0 };
        result.success(empty);
        return;
      }
      window.getLastWindow(ctx).then((win: window.Window): void => {
        result.success(readCutoutInsetsPx(win));
      }).catch((): void => {
        const empty: Record<string, Object> = { 'left': 0, 'top': 0, 'right': 0, 'bottom': 0 };
        result.success(empty);
      });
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
