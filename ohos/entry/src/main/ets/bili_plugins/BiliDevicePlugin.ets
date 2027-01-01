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
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { display, window } from '@kit.ArkUI';
import lazy { audio } from '@kit.AudioKit';
import { batteryInfo, deviceInfo, settings } from '@kit.BasicServicesKit';
import lazy { connection } from '@kit.NetworkKit';
import lazy { sensor, vibrator } from '@kit.SensorServiceKit';

class OrientationStreamHandler implements StreamHandler {
  private sink: EventSink | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private gravityCallback: ((data: sensor.GravityResponse) => void) | null = null;
  private accelCallback: ((data: sensor.AccelerometerResponse) => void) | null = null;
  private activeSensorId: sensor.SensorId | null = null;
  private accelFilteredX: number = 0;
  private accelFilteredY: number = 0;
  private accelFilteredZ: number = 0;
  private accelHasSample: boolean = false;
  private checkIsAutoRotate: boolean = false;
  private angleDegrees: number = 30;
  private lastEmitted: string | null = null;
  private pendingOrientation: string | null = null;
  private pendingCount: number = 0;
  private foreground: boolean = true;
  private onEnsureWindowListener: (() => void) | null = null;

  constructor(onEnsureWindowListener?: () => void) {
    this.onEnsureWindowListener = onEnsureWindowListener ?? null;
  }

  setAbilityContext(ctx: common.UIAbilityContext | null): void {
    this.abilityContext = ctx;
    if (ctx === null) {
      this.stopSensor();
    } else if (this.foreground && this.sink !== null && this.activeSensorId === null) {
      this.startSensor();
    }
  }

  setForeground(isForeground: boolean): void {
    if (this.foreground === isForeground) return;
    this.foreground = isForeground;
    if (!isForeground) {
      this.stopSensor();
    } else if (this.sink !== null && this.abilityContext !== null && this.activeSensorId === null) {
      this.startSensor();
    }
  }

  getCurrentOrientation(): string {
    return this.readInitialDisplayOrientation();
  }

  onListen(args: Object, events: EventSink): void {
    this.stopSensor();
    this.sink = events;
    this.parseArgs(args);
    this.lastEmitted = this.readInitialDisplayOrientation();
    this.pendingOrientation = null;
    this.pendingCount = 0;
    if (this.abilityContext !== null && this.foreground) {
      if (this.onEnsureWindowListener !== null) {
        this.onEnsureWindowListener();
      }
      this.startSensor();
    }
  }

  private startSensor(): void {
    if (this.activeSensorId !== null || !this.foreground) return;
    this.lastEmitted = this.readInitialDisplayOrientation();
    this.pendingOrientation = null;
    this.pendingCount = 0;
    this.accelHasSample = false;
    this.accelFilteredX = 0;
    this.accelFilteredY = 0;
    this.accelFilteredZ = 0;
    try {
      const cb = (data: sensor.GravityResponse): void => {
        this.handleGravityVector(data.x, data.y, data.z);
      };
      sensor.on(sensor.SensorId.GRAVITY, cb, { interval: 200000000 });
      this.gravityCallback = cb;
      this.activeSensorId = sensor.SensorId.GRAVITY;
      return;
    } catch (_) {
      this.gravityCallback = null;
      this.activeSensorId = null;
    }
    try {
      const alpha: number = 0.2;
      const accelCb = (data: sensor.AccelerometerResponse): void => {
        if (!this.accelHasSample) {
          this.accelFilteredX = data.x;
          this.accelFilteredY = data.y;
          this.accelFilteredZ = data.z;
          this.accelHasSample = true;
        } else {
          this.accelFilteredX = alpha * data.x + (1 - alpha) * this.accelFilteredX;
          this.accelFilteredY = alpha * data.y + (1 - alpha) * this.accelFilteredY;
          this.accelFilteredZ = alpha * data.z + (1 - alpha) * this.accelFilteredZ;
        }
        this.handleGravityVector(
          this.accelFilteredX,
          this.accelFilteredY,
          this.accelFilteredZ,
        );
      };
      sensor.on(sensor.SensorId.ACCELEROMETER, accelCb, { interval: 200000000 });
      this.accelCallback = accelCb;
      this.activeSensorId = sensor.SensorId.ACCELEROMETER;
    } catch (_) {
      this.accelCallback = null;
      this.activeSensorId = null;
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
    if (this.activeSensorId !== null) {
      if (this.activeSensorId === sensor.SensorId.GRAVITY && this.gravityCallback !== null) {
        try {
          sensor.off(sensor.SensorId.GRAVITY, this.gravityCallback);
        } catch (_) {}
      } else if (this.activeSensorId === sensor.SensorId.ACCELEROMETER && this.accelCallback !== null) {
        try {
          sensor.off(sensor.SensorId.ACCELEROMETER, this.accelCallback);
        } catch (_) {}
      }
    }
    this.gravityCallback = null;
    this.accelCallback = null;
    this.activeSensorId = null;
    this.accelHasSample = false;
    this.accelFilteredX = 0;
    this.accelFilteredY = 0;
    this.accelFilteredZ = 0;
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
      // HarmonyOS display.Orientation: LANDSCAPE=1 (landscapeLeft),
      // LANDSCAPE_INVERTED=3 (landscapeRight).
      const ori: display.Orientation = display.getDefaultDisplaySync().orientation;
      if (ori === display.Orientation.LANDSCAPE) {
        return 'landscapeLeft';
      }
      if (ori === display.Orientation.PORTRAIT_INVERTED) {
        return 'portraitDown';
      }
      if (ori === display.Orientation.LANDSCAPE_INVERTED) {
        return 'landscapeRight';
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

  private handleGravityVector(x: number, y: number, z: number): void {
    const sink: EventSink | null = this.sink;
    if (sink === null) return;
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

    this.lastEmitted = candidate;

    // Always emit orientation with isAutoRotate so Dart callers (e.g., horizontal
    // fullscreen flip when system rotation lock is on) can decide how to react.
    const payload: Record<string, Object> = {
      'orientation': candidate,
      'isAutoRotate': autoRotateEnabled,
    };
    try {
      sink.success(payload);
    } catch (_) {}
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
  private mainWindow: window.Window | null = null;
  private attachedWin: window.Window | null = null;
  private avoidAreaCb: ((data: window.AvoidAreaOptions) => void) | null = null;
  private windowSizeCb: ((_size: window.Size) => void) | null = null;
  private windowStatusCb: ((_status: window.WindowStatusType) => void) | null = null;
  private lastKey: string = '';
  private attachGen: number = 0;

  setMainWindow(win: window.Window | null): void {
    if (this.mainWindow === win) {
      if (win !== null && this.sink !== null && this.attachedWin !== win) {
        this.attachListeners();
      }
      return;
    }
    this.mainWindow = win;
    if (win !== null) {
      if (this.sink !== null) {
        this.attachListeners();
      }
    } else {
      this.attachGen++;
      this.detachListeners();
    }
  }

  setAbilityContext(ctx: common.UIAbilityContext | null): void {
    if (this.abilityContext === ctx) {
      if ((ctx !== null || this.mainWindow !== null) && this.sink !== null && this.attachedWin === null) {
        this.attachListeners();
      }
      return;
    }
    this.detachListeners();
    this.abilityContext = ctx;
    if (ctx === null) {
      this.attachGen++;
    }
    if (this.sink !== null && (ctx !== null || this.mainWindow !== null)) {
      this.attachListeners();
    }
  }

  onListen(_args: Object, events: EventSink): void {
    this.sink = events;
    this.lastKey = '';
    if (this.mainWindow !== null || this.abilityContext !== null) {
      this.attachListeners();
    }
  }

  onCancel(_args: Object): void {
    this.attachGen++;
    this.detachListeners();
    this.sink = null;
    this.lastKey = '';
  }

  stop(): void {
    this.attachGen++;
    this.detachListeners();
    this.sink = null;
    this.abilityContext = null;
    this.mainWindow = null;
    this.lastKey = '';
  }

  ensureAttached(): void {
    if (this.sink !== null && (this.mainWindow !== null || this.abilityContext !== null) && this.attachedWin === null) {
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
    try {
      sink.success(payload);
    } catch (_) {}
  }

  private attachToWindow(win: window.Window): void {
    this.detachListeners();
    this.attachedWin = win;
    this.emitFromWindow(win);

    this.avoidAreaCb = (data: window.AvoidAreaOptions): void => {
      if (data.type === window.AvoidAreaType.TYPE_CUTOUT) {
        this.emitFromWindow(win, data.area);
      } else if (
        data.type === window.AvoidAreaType.TYPE_SYSTEM ||
        data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR
      ) {
        this.emitFromWindow(win);
      }
    };
    this.windowSizeCb = (_size: window.Size): void => {
      this.emitFromWindow(win);
    };
    this.windowStatusCb = (_status: window.WindowStatusType): void => {
      this.emitFromWindow(win);
    };

    try {
      win.on('avoidAreaChange', this.avoidAreaCb);
    } catch (_) {}
    try {
      win.on('windowSizeChange', this.windowSizeCb);
    } catch (_) {}
    try {
      win.on('windowStatusChange', this.windowStatusCb);
    } catch (_) {}
  }

  private attachListeners(): void {
    if (this.sink === null) return;
    const gen: number = ++this.attachGen;
    const preferredWin: window.Window | null = this.mainWindow;
    if (preferredWin !== null) {
      this.attachToWindow(preferredWin);
      return;
    }
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null) return;
    window.getLastWindow(ctx).then((win: window.Window): void => {
      if (
        gen !== this.attachGen ||
        this.sink === null ||
        this.abilityContext !== ctx ||
        this.mainWindow !== null
      ) {
        return;
      }
      this.attachToWindow(win);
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
      if (this.windowStatusCb !== null) {
        try { win.off('windowStatusChange', this.windowStatusCb); } catch (_) {}
      }
    }
    this.attachedWin = null;
    this.avoidAreaCb = null;
    this.windowSizeCb = null;
    this.windowStatusCb = null;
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
  private listenGen: number = 0;

  onListen(_args: Object, events: EventSink): void {
    this.stop();
    this.sink = events;
    const gen: number = ++this.listenGen;
    readSystemVolumeInfo().then((info: SystemVolumeInfo): void => {
      if (gen !== this.listenGen || this.sink === null) return;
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
        const span: number = this.maxVolume - this.minVolume;
        const norm: number = span > 0
          ? Math.max(0, Math.min(1, (volumeLevel - this.minVolume) / span))
          : 0.5;
        try {
          sink.success(norm);
        } catch (_) {}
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
    this.listenGen++;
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
  private orientationHandler: OrientationStreamHandler = new OrientationStreamHandler((): void => {
    this.ensureWindowEventListener();
  });
  private cutoutHandler: CutoutStreamHandler = new CutoutStreamHandler();
  private volumeHandler: VolumeStreamHandler = new VolumeStreamHandler();
  private abilityContext: common.UIAbilityContext | null = null;
  private mainWindow: window.Window | null = null;
  private windowEventWin: window.Window | null = null;
  private windowEventCb: ((event: window.WindowEventType) => void) | null = null;
  private brightness: number = -1;
  private keepScreenOn: boolean = false;
  private minVolume: number = 0;
  private maxVolume: number = 15;
  private volumeRangeLoaded: boolean = false;
  private desiredVolumeLevel: number = -1;
  private volumeReapplyTimer: number = -1;
  private volumeWriteGen: number = 0;
  private brightnessGen: number = 0;
  private keepScreenOnGen: number = 0;
  private orientationGen: number = 0;
  private barsVisibleGen: number = 0;
  private immersiveStyleGen: number = 0;
  private colorModeOverride: string = 'system';
  private pendingSystemColorModeSync: boolean = false;
  private supportedHapticEffects: Map<string, boolean> = new Map<string, boolean>();
  private detached: boolean = false;

  setMainWindow(win: window.Window | null): void {
    if (win !== null && this.detached) {
      return;
    }
    if (this.mainWindow === win) {
      this.cutoutHandler.setMainWindow(win);
      if (win !== null && this.windowEventWin !== win) {
        this.attachWindowEventListener(win);
      }
      return;
    }
    const oldWin: window.Window | null = this.mainWindow;
    if (oldWin !== null) {
      if (this.brightness >= 0) {
        this.brightnessGen++;
        try {
          oldWin.setWindowBrightness(-1).catch((): void => {});
        } catch (_) {}
      }
      if (this.keepScreenOn) {
        this.keepScreenOnGen++;
        try {
          oldWin.setWindowKeepScreenOn(false).catch((): void => {});
        } catch (_) {}
      }
      this.brightness = -1;
      this.keepScreenOn = false;
    }
    this.mainWindow = win;
    this.cutoutHandler.setMainWindow(win);
    if (win !== null) {
      this.attachWindowEventListener(win);
    } else {
      this.detachWindowEventListener();
    }
  }

  onAppForeground(): void {
    if (this.detached) {
      return;
    }
    this.orientationHandler.setForeground(true);
  }

  onAppBackground(): void {
    this.orientationHandler.setForeground(false);
  }

  isFollowingSystemColorMode(): boolean {
    return this.colorModeOverride === 'system';
  }

  consumePendingSystemColorModeSync(): boolean {
    const pending: boolean = this.pendingSystemColorModeSync;
    this.pendingSystemColorModeSync = false;
    return pending;
  }

  applySystemBarForCurrentMode(colorMode?: ConfigurationConstant.ColorMode): void {
    this.pendingSystemColorModeSync = false;
    let isDark: boolean = false;
    if (this.colorModeOverride === 'dark') {
      isDark = true;
    } else if (this.colorModeOverride === 'light') {
      isDark = false;
    } else {
      const effectiveMode: ConfigurationConstant.ColorMode | undefined =
        colorMode !== undefined ? colorMode : this.abilityContext?.config.colorMode;
      isDark = effectiveMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    }
    const contentColor: string = isDark ? '#FFFFFF' : '#000000';
    const gen: number = ++this.immersiveStyleGen;
    this.getMainWindow().then(async (win: window.Window | null): Promise<void> => {
      if (win !== null && gen === this.immersiveStyleGen) {
        await win.setWindowSystemBarProperties({
          statusBarContentColor: contentColor,
          navigationBarContentColor: contentColor,
        });
      }
    }).catch((): void => {});
  }

  getUniqueClassName(): string {
    return 'BiliDevicePlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.detached = false;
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
    this.detached = true;
    this.brightnessGen++;
    this.keepScreenOnGen++;
    this.orientationGen++;
    this.barsVisibleGen++;
    this.immersiveStyleGen++;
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
    this.detachWindowEventListener();
    this.volumeWriteGen++;
    if (this.volumeReapplyTimer !== -1) {
      clearTimeout(this.volumeReapplyTimer);
      this.volumeReapplyTimer = -1;
    }
    AppStorage.setOrCreate(AV_VOLUME_PANEL_READY_KEY, false);
  }

  private replySuccess(result: MethodResult, value: Object | null): void {
    if (this.detached) return;
    try {
      result.success(value);
    } catch (_) {}
  }

  private replyError(result: MethodResult, code: string, message: string): void {
    if (this.detached) return;
    try {
      result.error(code, message, null);
    } catch (_) {}
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.detachWindowEventListener();
    this.abilityContext = binding.getAbility().context;
    this.orientationHandler.setForeground(true);
    const ctx: common.UIAbilityContext = this.abilityContext;
    if (this.mainWindow !== null) {
      this.attachWindowEventListener(this.mainWindow);
      this.cutoutHandler.setMainWindow(this.mainWindow);
    } else {
      window.getLastWindow(ctx).then((win: window.Window): void => {
        if (this.detached) {
          return;
        }
        if (this.abilityContext === ctx && this.mainWindow === null) {
          this.mainWindow = win;
          this.attachWindowEventListener(win);
          this.cutoutHandler.setMainWindow(win);
        }
      }).catch((): void => {});
    }
    this.orientationHandler.setAbilityContext(this.abilityContext);
    this.cutoutHandler.setAbilityContext(this.abilityContext);
  }

  onDetachedFromAbility(): void {
    const win: window.Window | null = this.mainWindow;
    if (win !== null) {
      if (this.brightness >= 0) {
        try {
          win.setWindowBrightness(-1).catch((): void => {});
        } catch (_) {}
      }
      if (this.keepScreenOn) {
        try {
          win.setWindowKeepScreenOn(false).catch((): void => {});
        } catch (_) {}
      }
    }
    this.brightness = -1;
    this.keepScreenOn = false;
    this.pendingSystemColorModeSync = false;
    this.brightnessGen++;
    this.keepScreenOnGen++;
    this.orientationGen++;
    this.barsVisibleGen++;
    this.immersiveStyleGen++;
    this.volumeWriteGen++;
    if (this.volumeReapplyTimer !== -1) {
      clearTimeout(this.volumeReapplyTimer);
      this.volumeReapplyTimer = -1;
    }
    AppStorage.setOrCreate(AV_VOLUME_PANEL_READY_KEY, false);
    this.detachWindowEventListener();
    this.abilityContext = null;
    this.mainWindow = null;
    this.orientationHandler.setAbilityContext(null);
    this.cutoutHandler.setMainWindow(null);
    this.cutoutHandler.setAbilityContext(null);
  }

  private ensureWindowEventListener(): void {
    if (this.windowEventWin !== null) return;
    if (this.mainWindow !== null) {
      this.attachWindowEventListener(this.mainWindow);
      return;
    }
    this.getMainWindow().catch((): void => {});
  }

  private attachWindowEventListener(win: window.Window): void {
    this.detachWindowEventListener();
    const cb = (event: window.WindowEventType): void => {
      if (event === window.WindowEventType.WINDOW_HIDDEN) {
        this.orientationHandler.setForeground(false);
      } else if (
        event === window.WindowEventType.WINDOW_SHOWN ||
        event === window.WindowEventType.WINDOW_ACTIVE
      ) {
        this.orientationHandler.setForeground(true);
      }
    };
    try {
      win.on('windowEvent', cb);
      this.windowEventWin = win;
      this.windowEventCb = cb;
    } catch (_) {}
  }

  private detachWindowEventListener(): void {
    if (this.windowEventWin !== null && this.windowEventCb !== null) {
      try {
        this.windowEventWin.off('windowEvent', this.windowEventCb);
      } catch (_) {}
    }
    this.windowEventWin = null;
    this.windowEventCb = null;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    const method: string = call.method;
    if (method === 'getBrightness') {
      this.readBrightness()
        .then((v: number): void => this.replySuccess(result, v))
        .catch((): void => this.replySuccess(result, 0.5));
      return;
    }
    if (method === 'setBrightness') {
      const rawBrightness: Object | undefined = call.argument('brightness');
      const value: number = typeof rawBrightness === 'number' && Number.isFinite(rawBrightness)
        ? rawBrightness
        : -1;
      const target: number = value < 0 ? -1 : Math.max(0.01, Math.min(1.0, value));
      this.brightness = target;
      const gen: number = ++this.brightnessGen;
      this.getMainWindow().then(async (win: window.Window | null): Promise<void> => {
        if (win !== null && gen === this.brightnessGen) {
          await win.setWindowBrightness(target);
        }
      }).catch((): void => {}).finally((): void => {
        this.replySuccess(result, null);
      });
      return;
    }
    if (method === 'getVolume') {
      this.readVolume()
        .then((v: number): void => this.replySuccess(result, v))
        .catch((): void => this.replySuccess(result, 0.5));
      return;
    }
    if (method === 'setVolume') {
      const rawVolume: Object | undefined = call.argument('volume');
      const value: number = typeof rawVolume === 'number' && Number.isFinite(rawVolume)
        ? Math.max(0, Math.min(1, rawVolume))
        : 0.5;
      this.writeVolume(value)
        .then((): void => this.replySuccess(result, null))
        .catch((): void => this.replySuccess(result, null));
      return;
    }
    if (method === 'getOrientation') {
      result.success(this.orientationHandler.getCurrentOrientation());
      return;
    }
    if (method === 'setOrientation') {
      const mode: string = typeof call.argument('orientation') === 'string'
        ? call.argument('orientation') as string
        : 'auto';
      // Align with readInitialDisplayOrientation():
      // LANDSCAPE = landscapeLeft, LANDSCAPE_INVERTED = landscapeRight.
      const orientation: window.Orientation = mode === 'portrait'
        ? window.Orientation.PORTRAIT
        : mode === 'landscapeLeft'
          ? window.Orientation.LANDSCAPE
          : mode === 'landscapeRight'
            ? window.Orientation.LANDSCAPE_INVERTED
            : mode === 'sensorLandscape'
              ? window.Orientation.AUTO_ROTATION_LANDSCAPE
              : window.Orientation.AUTO_ROTATION_RESTRICTED;
      const gen: number = ++this.orientationGen;
      this.getMainWindow().then(async (win: window.Window | null): Promise<void> => {
        if (win !== null && gen === this.orientationGen) {
          await win.setPreferredOrientation(orientation);
        }
      }).catch((): void => {}).finally((): void => {
        this.replySuccess(result, null);
      });
      return;
    }
    if (method === 'setSystemBarsVisible') {
      const visible: boolean = call.argument('visible') !== false;
      const gen: number = ++this.barsVisibleGen;
      this.getMainWindow().then(async (win: window.Window | null): Promise<void> => {
        if (win !== null && gen === this.barsVisibleGen) {
          await win.setWindowSystemBarEnable(visible ? ['status', 'navigation'] : []);
        }
      }).catch((): void => {}).finally((): void => {
        this.replySuccess(result, null);
      });
      return;
    }
    if (method === 'setImmersiveStyle') {
      this.pendingSystemColorModeSync = false;
      const statusLight: boolean = call.argument('statusLight') === true;
      const navLight: boolean = call.argument('navLight') === true;
      const gen: number = ++this.immersiveStyleGen;
      this.getMainWindow().then(async (win: window.Window | null): Promise<void> => {
        if (win !== null && gen === this.immersiveStyleGen) {
          await win.setWindowSystemBarProperties({
            statusBarContentColor: statusLight ? '#FFFFFF' : '#000000',
            navigationBarContentColor: navLight ? '#FFFFFF' : '#000000',
          });
        }
      }).catch((): void => {}).finally((): void => {
        this.replySuccess(result, null);
      });
      return;
    }
    if (method === 'setKeepScreenOn') {
      const on: boolean = call.argument('on') === true;
      this.keepScreenOn = on;
      const gen: number = ++this.keepScreenOnGen;
      this.getMainWindow().then(async (win: window.Window | null): Promise<void> => {
        if (win !== null && gen === this.keepScreenOnGen) {
          await win.setWindowKeepScreenOn(on);
        }
      }).catch((): void => {}).finally((): void => {
        this.replySuccess(result, null);
      });
      return;
    }
    if (method === 'setColorMode') {
      const mode: string = typeof call.argument('mode') === 'string'
        ? call.argument('mode') as string
        : 'system';
      const normalizedMode: string = mode === 'dark'
        ? 'dark'
        : mode === 'light'
          ? 'light'
          : 'system';
      const prevMode: string = this.colorModeOverride;
      this.colorModeOverride = normalizedMode;
      const ctx: common.UIAbilityContext | null = this.abilityContext;
      if (ctx !== null) {
        const colorMode: ConfigurationConstant.ColorMode = normalizedMode === 'dark'
          ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
          : normalizedMode === 'light'
            ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
            : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
        try {
          ctx.getApplicationContext().setColorMode(colorMode);
        } catch (_) {}
      }
      const returningToSystemFromOverride: boolean =
        ctx !== null && normalizedMode === 'system' && prevMode !== 'system';
      this.applySystemBarForCurrentMode(ctx?.config.colorMode);
      this.pendingSystemColorModeSync = returningToSystemFromOverride;
      result.success(null);
      return;
    }
    if (method === 'moveToBackground') {
      const ctx: common.UIAbilityContext | null = this.abilityContext;
      if (ctx === null) {
        result.success(false);
        return;
      }
      ctx.moveAbilityToBackground().then((): void => {
        this.replySuccess(result, true);
      }).catch((): void => {
        this.replySuccess(result, false);
      });
      return;
    }
    if (method === 'getDeviceStatus') {
      this.readDeviceStatus().then((status: Record<string, Object>): void => {
        this.replySuccess(result, status);
      }).catch((): void => {
        const fallback: Record<string, Object> = {
          'batteryLevel': 100,
          'charging': false,
          'network': 'none',
        };
        this.replySuccess(result, fallback);
      });
      return;
    }
    if (method === 'getCutoutInsets') {
      this.cutoutHandler.ensureAttached();
      this.getMainWindow().then((win: window.Window | null): void => {
        if (win !== null) {
          this.replySuccess(result, readCutoutInsetsPx(win));
        } else {
          const empty: Record<string, Object> = { 'left': 0, 'top': 0, 'right': 0, 'bottom': 0 };
          this.replySuccess(result, empty);
        }
      }).catch((): void => {
        const empty: Record<string, Object> = { 'left': 0, 'top': 0, 'right': 0, 'bottom': 0 };
        this.replySuccess(result, empty);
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
      const rawDuration: Object | undefined = call.argument('durationMs');
      const durationMs: number = typeof rawDuration === 'number' && Number.isFinite(rawDuration)
        ? Math.max(5, Math.min(200, Math.round(rawDuration)))
        : 12;
      const effectId: string = durationMs <= 15 ? 'haptic.effect.soft' : 'haptic.effect.sharp';
      const cachedSupport: boolean | undefined = this.supportedHapticEffects.get(effectId);
      try {
        if (cachedSupport !== undefined) {
          this.triggerVibration(effectId, durationMs, cachedSupport);
        } else {
          vibrator.isSupportEffect(effectId).then((supported: boolean): void => {
            this.supportedHapticEffects.set(effectId, supported);
            this.triggerVibration(effectId, durationMs, supported);
          }).catch((): void => {
            this.triggerVibration(effectId, durationMs, false);
          });
        }
      } catch (_) {}
      result.success(null);
      return;
    }
    result.notImplemented();
  }

  private triggerVibration(effectId: string, durationMs: number, usePreset: boolean): void {
    if (usePreset) {
      vibrator.startVibration(
        { type: 'preset', effectId: effectId, count: 1 },
        { id: 0, usage: 'touch' },
      ).catch((): void => {});
    } else {
      vibrator.startVibration(
        { type: 'time', duration: durationMs },
        { id: 0, usage: 'touch' },
      ).catch((): void => {});
    }
  }

  private async readDeviceStatus(): Promise<Record<string, Object>> {
    let netType: string = 'none';
    try {
      const netHandle: connection.NetHandle = await connection.getDefaultNet();
      if (netHandle.netId > 0) {
        const caps: connection.NetCapabilities = await connection.getNetCapabilities(netHandle);
        const types: Array<connection.NetBearType> = caps.bearerTypes;
        if (types.includes(connection.NetBearType.BEARER_WIFI)) netType = 'wifi';
        else if (types.includes(connection.NetBearType.BEARER_CELLULAR)) netType = 'mobile';
        else netType = 'other';
      }
    } catch (_) {}
    let batteryLevel: number = 100;
    let charging: boolean = false;
    try {
      const soc: number = batteryInfo.batterySOC;
      if (Number.isFinite(soc)) {
        batteryLevel = soc;
      }
      const chargeState: batteryInfo.BatteryChargeState = batteryInfo.chargingStatus;
      charging = chargeState === batteryInfo.BatteryChargeState.ENABLE ||
        chargeState === batteryInfo.BatteryChargeState.FULL;
    } catch (_) {}
    const status: Record<string, Object> = {
      'batteryLevel': batteryLevel,
      'charging': charging,
      'network': netType,
    };
    return status;
  }

  private async getMainWindow(): Promise<window.Window | null> {
    if (this.detached) {
      return null;
    }
    if (this.mainWindow !== null) {
      if (this.windowEventWin !== this.mainWindow) {
        this.attachWindowEventListener(this.mainWindow);
      }
      return this.mainWindow;
    }
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null) return null;
    try {
      const win: window.Window = await window.getLastWindow(ctx);
      if (this.detached) {
        return null;
      }
      if (this.abilityContext !== ctx) {
        return null;
      }
      if (this.mainWindow === null) {
        this.mainWindow = win;
        this.cutoutHandler.setMainWindow(win);
        if (this.windowEventWin !== win) {
          this.attachWindowEventListener(win);
        }
      }
      return this.mainWindow;
    } catch (_) {
      return null;
    }
  }

  private async readBrightness(): Promise<number> {
    if (this.brightness >= 0 && this.brightness <= 1) {
      return this.brightness;
    }
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx !== null) {
      try {
        const win: window.Window | null = await this.getMainWindow();
        if (win !== null) {
          const winBrightness: number = win.getWindowProperties().brightness;
          if (Number.isFinite(winBrightness) && winBrightness >= 0 && winBrightness <= 1) {
            return winBrightness;
          }
        }
      } catch (_) {}
      try {
        const raw: string = await settings.getValue(
          ctx,
          settings.display.SCREEN_BRIGHTNESS_STATUS,
          settings.domainName.DEVICE_SHARED,
        );
        if (typeof raw === 'string' && raw.length > 0) {
          const parsed: number = Number(raw);
          if (Number.isFinite(parsed) && parsed >= 0) {
            return Math.max(0.01, Math.min(1.0, parsed / 255));
          }
        }
      } catch (_) {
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
    const gen: number = ++this.volumeWriteGen;
    let curLevel: number = -1;
    const syncInfo: SystemVolumeInfo | null = readSystemVolumeSync();
    if (syncInfo !== null) {
      this.minVolume = syncInfo.min;
      this.maxVolume = syncInfo.max;
      this.volumeRangeLoaded = true;
      curLevel = syncInfo.current;
    } else if (!this.volumeRangeLoaded) {
      const info: SystemVolumeInfo = await readSystemVolumeInfo();
      if (gen !== this.volumeWriteGen) return;
      this.minVolume = info.min;
      this.maxVolume = info.max;
      this.volumeRangeLoaded = true;
      curLevel = info.current;
    }
    if (gen !== this.volumeWriteGen) return;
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
    if (syncInfo === null && curLevel < 0) {
      const info: SystemVolumeInfo = await readSystemVolumeInfo();
      if (gen !== this.volumeWriteGen) return;
      this.minVolume = info.min;
      this.maxVolume = info.max;
      this.volumeRangeLoaded = true;
      curLevel = info.current;
      if (AppStorage.get<number>(AV_VOLUME_PANEL_LEVEL_KEY) !== targetLevel) {
        AppStorage.setOrCreate(AV_VOLUME_PANEL_LEVEL_KEY, targetLevel);
        return;
      }
    }
    // If physical volume keys moved system volume while the panel prop still holds
    // targetLevel, bounce through the current real volume so ArkUI re-emits the change.
    if (curLevel >= this.minVolume && curLevel <= this.maxVolume && curLevel !== targetLevel) {
      AppStorage.setOrCreate(AV_VOLUME_PANEL_LEVEL_KEY, curLevel);
      this.volumeReapplyTimer = setTimeout((): void => {
        this.volumeReapplyTimer = -1;
        if (gen === this.volumeWriteGen && this.desiredVolumeLevel === targetLevel) {
          AppStorage.setOrCreate(AV_VOLUME_PANEL_LEVEL_KEY, targetLevel);
        }
      }, 32);
    }
  }
}
