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
    if (ctx === null) {
      this.stopSensor();
    } else if (this.sink !== null && this.gravityCallback === null) {
      this.startSensor();
    }
  }

  onListen(args: Object, events: EventSink): void {
    this.stopSensor();
    this.sink = events;
    this.parseArgs(args);
    this.lastEmitted = this.readInitialDisplayOrientation();
    this.pendingOrientation = null;
    this.pendingCount = 0;
    if (this.abilityContext !== null) {
      this.startSensor();
    }
  }

  private startSensor(): void {
    if (this.gravityCallback !== null) return;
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
    if (ctx === null) return false;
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

    const autoRotateEnabled: boolean = this.isSystemAutoRotateEnabled();
    this.pendingOrientation = null;
    this.pendingCount = 0;
    if (this.checkIsAutoRotate && !autoRotateEnabled) {
      return;
    }

    this.lastEmitted = candidate;

    const payload: Record<string, Object> = {
      'orientation': candidate,
      'isAutoRotate': autoRotateEnabled,
    };
    sink.success(payload);
  }
}

function readCutoutInsetsPx(
  win: window.Window,
  overrideArea?: window.AvoidArea,
): Record<string, Object> {
  let left: number = 0;
  let top: number = 0;
  let right: number = 0;
  let bottom: number = 0;
  try {
    const cutout: window.AvoidArea = overrideArea ?? win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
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
  private attachGen: number = 0;

  setAbilityContext(ctx: common.UIAbilityContext | null): void {
    if (this.abilityContext === ctx) {
      if (ctx !== null && this.sink !== null && this.attachedWin === null) {
        this.attachListeners();
      }
      return;
    }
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

  stop(): void {
    this.detachListeners();
    this.sink = null;
    this.abilityContext = null;
    this.lastKey = '';
  }

  ensureAttached(): void {
    if (this.sink !== null && this.abilityContext !== null && this.attachedWin === null) {
      this.attachListeners();
    }
  }

  private emitFromWindow(win: window.Window, overrideArea?: window.AvoidArea): void {
    const sink: EventSink | null = this.sink;
    if (sink === null) return;
    const payload: Record<string, Object> = readCutoutInsetsPx(win, overrideArea);
    const key: string = `${payload['left']}_${payload['top']}_${payload['right']}_${payload['bottom']}`;
    if (key === this.lastKey) return;
    this.lastKey = key;
    sink.success(payload);
  }

  private attachListeners(): void {
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null || this.sink === null) return;
    const gen: number = ++this.attachGen;
    window.getLastWindow(ctx).then((win: window.Window): void => {
      if (gen !== this.attachGen || this.sink === null || this.abilityContext !== ctx) return;
      this.detachListeners();
      this.attachedWin = win;
      this.emitFromWindow(win);

      this.avoidAreaCb = (data: window.AvoidAreaOptions): void => {
        if (data.type === window.AvoidAreaType.TYPE_CUTOUT) {
          this.emitFromWindow(win, data.area);
        } else if (data.type === window.AvoidAreaType.TYPE_SYSTEM) {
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

export const AV_VOLUME_PANEL_LEVEL_KEY: string = 'bili_av_volume_panel_level';
export const AV_VOLUME_PANEL_READY_KEY: string = 'bili_av_volume_panel_ready';

export interface SystemVolumeInfo {
  current: number;
  min: number;
  max: number;
}

export function readSystemVolumeSync(): SystemVolumeInfo | null {
  try {
    const vm: audio.AudioVolumeManager = audio.getAudioManager().getVolumeManager();
    const cur: number = vm.getVolumeByStream(audio.StreamUsage.STREAM_USAGE_MOVIE);
    const minV: number = vm.getMinVolumeByStream(audio.StreamUsage.STREAM_USAGE_MOVIE);
    const maxV: number = vm.getMaxVolumeByStream(audio.StreamUsage.STREAM_USAGE_MOVIE);
    if (Number.isFinite(cur) && Number.isFinite(minV) && Number.isFinite(maxV) && maxV > minV) {
      return { current: cur, min: minV, max: maxV };
    }
  } catch (_) {}
  return null;
}

export async function readSystemVolumeInfo(): Promise<SystemVolumeInfo> {
  const syncInfo: SystemVolumeInfo | null = readSystemVolumeSync();
  if (syncInfo !== null) {
    return syncInfo;
  }
  try {
    const vm: audio.AudioVolumeManager = audio.getAudioManager().getVolumeManager();
    const group: audio.AudioVolumeGroupManager = await vm.getVolumeGroupManager(audio.DEFAULT_VOLUME_GROUP_ID);
    const cur: number = await group.getVolume(audio.AudioVolumeType.MEDIA);
    const minV: number = await group.getMinVolume(audio.AudioVolumeType.MEDIA);
    const maxV: number = await group.getMaxVolume(audio.AudioVolumeType.MEDIA);
    if (Number.isFinite(cur) && Number.isFinite(minV) && Number.isFinite(maxV) && maxV > minV) {
      return { current: cur, min: minV, max: maxV };
    }
  } catch (_) {}
  return { current: 7, min: 0, max: 15 };
}

class VolumeStreamHandler implements StreamHandler {
  private sink: EventSink | null = null;
  private volumeManager: audio.AudioVolumeManager | null = null;
  private streamVolumeCb: ((event: audio.StreamVolumeEvent) => void) | null = null;
  private legacyVolumeCb: ((event: audio.VolumeEvent) => void) | null = null;
  private minVolume: number = 0;
  private maxVolume: number = 15;

  onListen(_args: Object, events: EventSink): void {
    this.stop();
    this.sink = events;
    readSystemVolumeInfo().then((info: SystemVolumeInfo): void => {
      this.minVolume = info.min;
      this.maxVolume = info.max;
    }).catch((): void => {});
    try {
      const vm: audio.AudioVolumeManager = audio.getAudioManager().getVolumeManager();
      this.volumeManager = vm;
      const handleVolumeChange = (volumeLevel: number): void => {
        const sink: EventSink | null = this.sink;
        if (sink === null) return;
        const syncInfo: SystemVolumeInfo | null = readSystemVolumeSync();
        if (syncInfo !== null) {
          this.minVolume = syncInfo.min;
          this.maxVolume = syncInfo.max;
        }
        if (AppStorage.get<boolean>(AV_VOLUME_PANEL_READY_KEY) === true &&
          AppStorage.get<number>(AV_VOLUME_PANEL_LEVEL_KEY) !== volumeLevel) {
          AppStorage.setOrCreate(AV_VOLUME_PANEL_LEVEL_KEY, volumeLevel);
        }
        const span: number = this.maxVolume - this.minVolume;
        const norm: number = span > 0
          ? Math.max(0, Math.min(1, (volumeLevel - this.minVolume) / span))
          : 0.5;
        sink.success(norm);
      };
      try {
        this.streamVolumeCb = (event: audio.StreamVolumeEvent): void => {
          handleVolumeChange(event.volume);
        };
        vm.on('streamVolumeChange', audio.StreamUsage.STREAM_USAGE_MOVIE, this.streamVolumeCb);
      } catch (_) {
        this.streamVolumeCb = null;
        this.legacyVolumeCb = (event: audio.VolumeEvent): void => {
          if (event.volumeType === audio.AudioVolumeType.MEDIA) {
            handleVolumeChange(event.volume);
          }
        };
        vm.on('volumeChange', this.legacyVolumeCb);
      }
    } catch (_) {
      this.streamVolumeCb = null;
      this.legacyVolumeCb = null;
    }
  }

  onCancel(_args: Object): void {
    this.stop();
  }

  stop(): void {
    if (this.volumeManager !== null) {
      if (this.streamVolumeCb !== null) {
        try {
          this.volumeManager.off('streamVolumeChange', this.streamVolumeCb);
        } catch (_) {}
      }
      if (this.legacyVolumeCb !== null) {
        try {
          this.volumeManager.off('volumeChange', this.legacyVolumeCb);
        } catch (_) {}
      }
    }
    this.volumeManager = null;
    this.streamVolumeCb = null;
    this.legacyVolumeCb = null;
    this.sink = null;
  }
}

export class BiliDevicePlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private orientationChannel: EventChannel | null = null;
  private cutoutChannel: EventChannel | null = null;
  private volumeChannel: EventChannel | null = null;
  private orientationHandler: OrientationStreamHandler = new OrientationStreamHandler();
  private cutoutHandler: CutoutStreamHandler = new CutoutStreamHandler();
  private volumeHandler: VolumeStreamHandler = new VolumeStreamHandler();
  private abilityContext: common.UIAbilityContext | null = null;
  private brightness: number = -1;
  private minVolume: number = 0;
  private maxVolume: number = 15;
  private volumeRangeLoaded: boolean = false;
  private desiredVolumeLevel: number = -1;
  private volumeReapplyTimer: number = -1;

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
    this.volumeChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/volume');
    this.volumeChannel.setStreamHandler(this.volumeHandler);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.methodChannel?.setMethodCallHandler(null);
    this.methodChannel = null;
    this.orientationChannel?.setStreamHandler(null);
    this.orientationChannel = null;
    this.orientationHandler.stop();
    this.cutoutChannel?.setStreamHandler(null);
    this.cutoutChannel = null;
    this.cutoutHandler.stop();
    this.volumeChannel?.setStreamHandler(null);
    this.volumeChannel = null;
    this.volumeHandler.stop();
    if (this.volumeReapplyTimer !== -1) {
      clearTimeout(this.volumeReapplyTimer);
      this.volumeReapplyTimer = -1;
    }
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
      this.readBrightness().then((v: number): void => result.success(v)).catch((): void => result.success(0.5));
      return;
    }
    if (method === 'setBrightness') {
      const value: number = typeof call.argument('brightness') === 'number'
        ? call.argument('brightness') as number
        : -1;
      const target: number = value < 0 ? -1 : Math.max(0.01, Math.min(1.0, value));
      this.brightness = target;
      this.withWindow((win: window.Window): void => {
        win.setWindowBrightness(target).catch((): void => {});
      });
      result.success(null);
      return;
    }
    if (method === 'getVolume') {
      this.readVolume().then((v: number): void => result.success(v)).catch((): void => result.success(0.5));
      return;
    }
    if (method === 'setVolume') {
      const value: number = typeof call.argument('volume') === 'number'
        ? Math.max(0, Math.min(1, call.argument('volume') as number))
        : 0.5;
      this.writeVolume(value).then((): void => result.success(null)).catch((): void => result.success(null));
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
      this.cutoutHandler.ensureAttached();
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

  private async readBrightness(): Promise<number> {
    if (this.brightness >= 0 && this.brightness <= 1) {
      return this.brightness;
    }
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx !== null) {
      try {
        const win: window.Window = await window.getLastWindow(ctx);
        const winBrightness: number = win.getWindowProperties().brightness;
        if (Number.isFinite(winBrightness) && winBrightness >= 0 && winBrightness <= 1) {
          return winBrightness;
        }
      } catch (_) {}
      try {
        const raw: string = settings.getValueSync(
          ctx,
          settings.display.SCREEN_BRIGHTNESS_STATUS,
          '128',
          settings.domainName.DEVICE_SHARED,
        );
        const parsed: number = Number(raw);
        if (Number.isFinite(parsed) && parsed >= 0) {
          return Math.max(0.01, Math.min(1.0, parsed / 255));
        }
      } catch (_) {}
    }
    return 0.5;
  }

  private async readVolume(): Promise<number> {
    const info: SystemVolumeInfo = await readSystemVolumeInfo();
    this.minVolume = info.min;
    this.maxVolume = info.max;
    this.volumeRangeLoaded = true;
    const span: number = info.max - info.min;
    return span > 0 ? Math.max(0, Math.min(1, (info.current - info.min) / span)) : 0.5;
  }

  private async writeVolume(volume: number): Promise<void> {
    let curLevel: number = -1;
    const syncInfo: SystemVolumeInfo | null = readSystemVolumeSync();
    if (syncInfo !== null) {
      this.minVolume = syncInfo.min;
      this.maxVolume = syncInfo.max;
      this.volumeRangeLoaded = true;
      curLevel = syncInfo.current;
    } else if (!this.volumeRangeLoaded) {
      const info: SystemVolumeInfo = await readSystemVolumeInfo();
      this.minVolume = info.min;
      this.maxVolume = info.max;
      this.volumeRangeLoaded = true;
      curLevel = info.current;
    }
    const clamped: number = Math.max(0, Math.min(1, volume));
    const span: number = this.maxVolume - this.minVolume;
    const targetLevel: number = Math.max(
      this.minVolume,
      Math.min(this.maxVolume, Math.round(this.minVolume + clamped * span)),
    );
    this.desiredVolumeLevel = targetLevel;
    if (this.volumeReapplyTimer !== -1) {
      clearTimeout(this.volumeReapplyTimer);
      this.volumeReapplyTimer = -1;
    }
    if (AppStorage.get<boolean>(AV_VOLUME_PANEL_READY_KEY) !== true) {
      AppStorage.setOrCreate(AV_VOLUME_PANEL_LEVEL_KEY, targetLevel);
      AppStorage.setOrCreate(AV_VOLUME_PANEL_READY_KEY, true);
      return;
    }
    const prevProp: number | undefined = AppStorage.get<number>(AV_VOLUME_PANEL_LEVEL_KEY);
    if (prevProp !== targetLevel) {
      AppStorage.setOrCreate(AV_VOLUME_PANEL_LEVEL_KEY, targetLevel);
      return;
    }
    // If physical volume keys moved system volume while the panel prop still holds
    // targetLevel, bounce through the current real volume so ArkUI re-emits the change.
    if (curLevel >= this.minVolume && curLevel <= this.maxVolume && curLevel !== targetLevel) {
      AppStorage.setOrCreate(AV_VOLUME_PANEL_LEVEL_KEY, curLevel);
      this.volumeReapplyTimer = setTimeout((): void => {
        this.volumeReapplyTimer = -1;
        if (this.desiredVolumeLevel === targetLevel) {
          AppStorage.setOrCreate(AV_VOLUME_PANEL_LEVEL_KEY, targetLevel);
        }
      }, 0);
    }
  }
}
