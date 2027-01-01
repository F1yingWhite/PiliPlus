import {
  AbilityAware,
  AbilityPluginBinding,
  FlutterPlugin,
  FlutterPluginBinding,
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult,
} from '@ohos/flutter_ohos';
import { common } from '@kit.AbilityKit';
import lazy { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { window } from '@kit.ArkUI';
import lazy { audio } from '@kit.AudioKit';
import { batteryInfo, deviceInfo } from '@kit.BasicServicesKit';
import lazy { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import lazy { photoAccessHelper } from '@kit.MediaLibraryKit';
import lazy { connection } from '@kit.NetworkKit';
import lazy { vibrator } from '@kit.SensorServiceKit';
import lazy { systemShare } from '@kit.ShareKit';

const CHANNEL_NAME: string = 'com.piliplus.harmony/native';
const WRITE_RETRY_BYTES: number = 64 * 1024;
const SHARE_CLEANUP_GRACE_MS: number = 10000;
const SHARE_CLEANUP_MAX_TTL_MS: number = 5 * 60 * 1000;

class NativeShareTempLease {
  readonly path: string;
  private readonly onRemoved: (lease: NativeShareTempLease) => void;
  private removed: boolean = false;
  private timerId: number = -1;
  private maxTtlTimerId: number = -1;
  private controller: systemShare.ShareController | null = null;
  private readonly onFinished: () => void = (): void => {
    this.scheduleCleanup();
  };

  constructor(path: string, onRemoved: (lease: NativeShareTempLease) => void) {
    this.path = path;
    this.onRemoved = onRemoved;
    this.maxTtlTimerId = setTimeout((): void => {
      this.remove();
    }, SHARE_CLEANUP_MAX_TTL_MS);
  }

  attach(controller: systemShare.ShareController): void {
    if (this.removed) return;
    this.controller = controller;
    try { controller.on('shareCompleted', this.onFinished); } catch (_) {}
    try { controller.on('dismiss', this.onFinished); } catch (_) {}
  }

  isRemoved(): boolean {
    return this.removed;
  }

  private scheduleCleanup(): void {
    if (this.removed || this.timerId >= 0) return;
    this.timerId = setTimeout((): void => {
      this.remove();
    }, SHARE_CLEANUP_GRACE_MS);
  }

  remove(): void {
    if (this.removed) return;
    this.removed = true;
    if (this.timerId >= 0) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
    if (this.maxTtlTimerId >= 0) {
      clearTimeout(this.maxTtlTimerId);
      this.maxTtlTimerId = -1;
    }
    if (this.controller !== null) {
      try { this.controller.off('shareCompleted', this.onFinished); } catch (_) {}
      try { this.controller.off('dismiss', this.onFinished); } catch (_) {}
      this.controller = null;
    }
    fs.unlink(this.path).catch((): void => {});
    this.onRemoved(this);
  }
}

/**
 * Federated Flutter OHOS plugin (`bili_harmony_native`).
 *
 * Exposes `com.piliplus.harmony/native` for HarmonyOS liquid glass / window
 * material capabilities, plus standalone implementations of photo gallery save,
 * systemShare, device/window controls, and capability queries.
 */
export default class BiliHarmonyNativePlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private channel: MethodChannel | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private detached: boolean = false;
  private brightness: number = 0.5;
  private brightnessModified: boolean = false;
  private keepScreenOn: boolean = false;
  private nextTempId: number = 0;
  private activeShareLeases: Set<NativeShareTempLease> = new Set<NativeShareTempLease>();

  getUniqueClassName(): string {
    return 'BiliHarmonyNativePlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.detached = false;
    this.channel = new MethodChannel(binding.getBinaryMessenger(), CHANNEL_NAME);
    this.channel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.detached = true;
    this.channel?.setMethodCallHandler(null);
    this.channel = null;
    const leases: Array<NativeShareTempLease> = Array.from(this.activeShareLeases);
    for (let i = 0; i < leases.length; i++) {
      leases[i].remove();
    }
    this.activeShareLeases.clear();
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
    this.abilityContext = binding.getAbility().context;
  }

  onDetachedFromAbility(): void {
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    const restoreBrightness: boolean = this.brightnessModified;
    const restoreKeepScreenOn: boolean = this.keepScreenOn;
    this.abilityContext = null;
    this.brightnessModified = false;
    this.keepScreenOn = false;
    if (restoreBrightness) {
      this.brightness = 0.5;
    }
    if (ctx !== null && (restoreBrightness || restoreKeepScreenOn)) {
      window.getLastWindow(ctx).then((win: window.Window): void => {
        if (restoreBrightness) {
          win.setWindowBrightness(-1).catch((): void => {});
        }
        if (restoreKeepScreenOn) {
          win.setWindowKeepScreenOn(false).catch((): void => {});
        }
      }).catch((): void => {});
    }
    const leases: Array<NativeShareTempLease> = Array.from(this.activeShareLeases);
    for (let i = 0; i < leases.length; i++) {
      leases[i].remove();
    }
    this.activeShareLeases.clear();
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (this.detached) {
      result.error('DETACHED', 'Plugin detached', null);
      return;
    }
    const method: string = call.method;

    if (method === 'getPlatformVersion') {
      result.success(deviceInfo.osFullName || 'HarmonyOS');
      return;
    }

    if (method === 'getCapabilities') {
      const apiVersion: number = deviceInfo.sdkApiVersion ?? 0;
      const payload: Record<string, Object> = {
        'apiVersion': apiVersion,
        'osFullName': deviceInfo.osFullName ?? '',
        'brand': deviceInfo.brand ?? '',
        'model': deviceInfo.productModel ?? '',
        'abiList': deviceInfo.abiList ?? '',
        'supportsLiquidGlass': apiVersion >= 18,
        'supportsPiP': false,
      };
      result.success(payload);
      return;
    }

    if (method === 'getMaterialCapabilities') {
      const apiVersion: number = deviceInfo.sdkApiVersion ?? 0;
      const supportsLiquidGlass: boolean = apiVersion >= 18;
      const payload: Record<string, Object> = {
        'apiVersion': apiVersion,
        'supportsLiquidGlass': supportsLiquidGlass,
        'supportsWindowBlur': apiVersion >= 12,
        'recommendedBlurSigma': supportsLiquidGlass ? 26.0 : 20.0,
      };
      result.success(payload);
      return;
    }

    if (method === 'configureWindowMaterial') {
      const backgroundHex: string = typeof call.argument('backgroundHex') === 'string'
        ? call.argument('backgroundHex') as string
        : '';
      const fullScreenLayout: boolean = call.argument('fullScreenLayout') !== false;
      this.withWindow((win: window.Window): void => {
        win.setWindowLayoutFullScreen(fullScreenLayout).catch((): void => {});
        if (backgroundHex.length > 0) {
          try {
            win.setWindowBackgroundColor(backgroundHex);
          } catch (_) {}
        }
      });
      result.success(true);
      return;
    }

    // Standalone device / window helpers (fallback if host BiliDevicePlugin is absent)
    if (method === 'getBrightness') {
      result.success(this.brightness);
      return;
    }
    if (method === 'setBrightness') {
      const rawBrightness: Object | undefined = call.argument('brightness');
      const value: number = typeof rawBrightness === 'number' && Number.isFinite(rawBrightness)
        ? rawBrightness
        : -1;
      this.brightness = value < 0 ? 0.5 : Math.max(0.01, Math.min(1.0, value));
      this.brightnessModified = value >= 0;
      const targetBrightness: number = value < 0 ? -1 : this.brightness;
      this.withWindow((win: window.Window): void => {
        win.setWindowBrightness(targetBrightness).catch((): void => {});
      });
      result.success(null);
      return;
    }
    if (method === 'getVolume') {
      this.readVolume()
        .then((v: number): void => this.replySuccess(result, v))
        .catch((): void => this.replySuccess(result, 0.5));
      return;
    }
    if (method === 'setVolume') {
      result.success(null);
      return;
    }
    if (method === 'setKeepScreenOn') {
      const on: boolean = call.argument('on') === true;
      this.keepScreenOn = on;
      this.withWindow((win: window.Window): void => {
        win.setWindowKeepScreenOn(on).catch((): void => {});
      });
      result.success(null);
      return;
    }
    if (method === 'setOrientation') {
      const mode: string = typeof call.argument('orientation') === 'string'
        ? call.argument('orientation') as string
        : 'auto';
      // Align with BiliDevicePlugin / HarmonyOS display.Orientation:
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
    if (method === 'haptic') {
      const rawDuration: Object | undefined = call.argument('durationMs');
      const durationMs: number = typeof rawDuration === 'number' && Number.isFinite(rawDuration)
        ? Math.max(5, Math.min(200, Math.round(rawDuration)))
        : 12;
      try {
        vibrator.startVibration(
          { type: 'time', duration: durationMs },
          { id: 0, usage: 'touch' },
        ).catch((): void => {});
      } catch (_) {}
      result.success(null);
      return;
    }
    if (method === 'getDeviceStatus') {
      this.readDeviceStatus().then((status: Record<string, Object>): void => {
        this.replySuccess(result, status);
      }).catch((): void => {
        const fallback: Record<string, Object> = {
          'batteryLevel': -1,
          'charging': false,
          'network': 'none',
        };
        this.replySuccess(result, fallback);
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
    if (method === 'moveToBackground') {
      const bgCtx: common.UIAbilityContext | null = this.abilityContext;
      if (bgCtx === null) {
        result.success(false);
        return;
      }
      bgCtx.moveAbilityToBackground().then((): void => {
        this.replySuccess(result, true);
      }).catch((): void => {
        this.replySuccess(result, false);
      });
      return;
    }

    // Standalone media export / systemShare helpers
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (method === 'saveImageToGallery') {
      const rawBytes: Object | null | undefined = call.argument('bytes');
      const bytes: Uint8Array | null = rawBytes instanceof Uint8Array ? rawBytes : null;
      const ext: string = this.sanitizeExt(typeof call.argument('ext') === 'string' ? call.argument('ext') as string : 'png');
      const title: string = typeof call.argument('title') === 'string' && (call.argument('title') as string).length > 0
        ? call.argument('title') as string
        : 'PiliPlus';
      if (ctx === null || bytes === null || bytes.byteLength === 0) {
        result.success(false);
        return;
      }
      this.saveImage(ctx, bytes, ext, title)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((err: Object): void => this.replyError(result, 'GALLERY_FAILED', String(err)));
      return;
    }
    if (method === 'shareText') {
      const text: string = typeof call.argument('text') === 'string' ? call.argument('text') as string : '';
      const title: string = typeof call.argument('title') === 'string' ? call.argument('title') as string : 'PiliPlus';
      if (ctx === null || text.length === 0) {
        result.success(false);
        return;
      }
      this.shareText(ctx, text, title)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((err: Object): void => this.replyError(result, 'SHARE_FAILED', String(err)));
      return;
    }
    if (method === 'shareImageBytes') {
      const rawBytes: Object | null | undefined = call.argument('bytes');
      const bytes: Uint8Array | null = rawBytes instanceof Uint8Array ? rawBytes : null;
      const ext: string = this.sanitizeExt(typeof call.argument('ext') === 'string' ? call.argument('ext') as string : 'png');
      const title: string = typeof call.argument('title') === 'string' ? call.argument('title') as string : '分享图片';
      if (ctx === null || bytes === null || bytes.byteLength === 0) {
        result.success(false);
        return;
      }
      this.shareImageBytes(ctx, bytes, ext, title)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((err: Object): void => this.replyError(result, 'SHARE_FAILED', String(err)));
      return;
    }
    if (method === 'shareFile') {
      const filePath: string = typeof call.argument('filePath') === 'string' ? call.argument('filePath') as string : '';
      const title: string = typeof call.argument('title') === 'string' ? call.argument('title') as string : '分享文件';
      if (ctx === null || filePath.length === 0) {
        result.success(false);
        return;
      }
      this.shareFile(ctx, filePath, title)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((err: Object): void => this.replyError(result, 'SHARE_FAILED', String(err)));
      return;
    }
    if (method === 'exportFileWithPicker') {
      const sourcePath: string = typeof call.argument('sourcePath') === 'string' ? call.argument('sourcePath') as string : '';
      const fileName: string = typeof call.argument('fileName') === 'string' ? call.argument('fileName') as string : 'export.mp4';
      const suffix: string = typeof call.argument('suffix') === 'string' ? call.argument('suffix') as string : '.mp4';
      if (ctx === null || sourcePath.length === 0) {
        result.success(false);
        return;
      }
      this.exportFileWithPicker(ctx, sourcePath, fileName, suffix)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((err: Object): void => this.replyError(result, 'EXPORT_FAILED', String(err)));
      return;
    }
    if (method === 'saveBytesWithPicker') {
      const rawBytes: Object | null | undefined = call.argument('bytes');
      const bytes: Uint8Array | null = rawBytes instanceof Uint8Array ? rawBytes : null;
      const fileName: string = typeof call.argument('fileName') === 'string' ? call.argument('fileName') as string : 'export.bin';
      const suffix: string = typeof call.argument('suffix') === 'string' ? call.argument('suffix') as string : '.bin';
      if (ctx === null || bytes === null) {
        result.success(null);
        return;
      }
      this.saveBytesWithPicker(ctx, bytes, fileName, suffix)
        .then((savedUri: string | null): void => this.replySuccess(result, savedUri))
        .catch((err: Object): void => this.replyError(result, 'EXPORT_FAILED', String(err)));
      return;
    }

    result.notImplemented();
  }

  private withWindow(action: (win: window.Window) => void): void {
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null) return;
    window.getLastWindow(ctx).then((win: window.Window): void => {
      if (this.abilityContext !== ctx) return;
      action(win);
    }).catch((): void => {});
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
    let batteryLevel: number = -1;
    try {
      batteryLevel = batteryInfo.batterySOC;
    } catch (_) {}
    let charging: boolean = false;
    try {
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

  private async readVolume(): Promise<number> {
    const manager: audio.AudioVolumeManager = audio.getAudioManager().getVolumeManager();
    const group: audio.AudioVolumeGroupManager = await manager.getVolumeGroupManager(audio.DEFAULT_VOLUME_GROUP_ID);
    const cur: number = await group.getVolume(audio.AudioVolumeType.MEDIA);
    const min: number = await group.getMinVolume(audio.AudioVolumeType.MEDIA);
    const max: number = await group.getMaxVolume(audio.AudioVolumeType.MEDIA);
    if (Number.isFinite(cur) && Number.isFinite(min) && Number.isFinite(max) && max > min) {
      return Math.max(0, Math.min(1, (cur - min) / (max - min)));
    }
    return 0.5;
  }

  private sanitizeExt(raw: string): string {
    const cleaned: string = raw.trim().toLowerCase().replace(/^\.+/, '');
    return /^[a-z0-9]{1,8}$/.test(cleaned) ? cleaned : 'png';
  }

  private sanitizeGalleryTitle(raw: string): string {
    let cleaned: string = raw
      .replace(/[\\\/:*?"'`<>|{}\[\].\r\n\t\x00-\x1f]+/g, '_')
      .replace(/\s+/g, ' ')
      .trim();
    if (cleaned.length > 64) {
      let end: number = 64;
      const lastCode: number = cleaned.charCodeAt(end - 1);
      if (lastCode >= 0xD800 && lastCode <= 0xDBFF) {
        end = 63;
      }
      cleaned = cleaned.substring(0, end).trim();
    }
    return cleaned.length > 0 ? cleaned : 'PiliPlus';
  }

  private isUserCancelError(err: Object | null | undefined): boolean {
    if (err === null || err === undefined) return false;
    if (typeof err === 'object') {
      const rec: Record<string, Object> = err as Record<string, Object>;
      const message: Object | undefined = rec['message'];
      if (typeof message === 'string') {
        const lower: string = message.toLowerCase();
        if (
          lower.includes('cancel') ||
          lower.includes('user reject') ||
          lower.includes('user denied') ||
          message.includes('取消')
        ) {
          return true;
        }
      }
    }
    const rawText: string = String(err);
    const text: string = rawText.toLowerCase();
    return (
      text.includes('cancel') ||
      text.includes('user reject') ||
      text.includes('user denied') ||
      rawText.includes('取消')
    );
  }

  private async requestGalleryCreationUri(
    helper: photoAccessHelper.PhotoAccessHelper,
    srcUri: string,
    title: string,
    ext: string,
    photoType: photoAccessHelper.PhotoType,
  ): Promise<string> {
    const safeTitle: string = this.sanitizeGalleryTitle(title);
    if (typeof helper.showSingleAssetCreationDialogEx === 'function') {
      const setting: photoAccessHelper.CreationSetting = {
        title: safeTitle,
        fileNameExtension: ext,
        photoType: photoType,
      };
      return await helper.showSingleAssetCreationDialogEx(srcUri, setting, true);
    }
    const config: photoAccessHelper.PhotoCreationConfig = {
      title: safeTitle,
      fileNameExtension: ext,
      photoType: photoType,
    };
    const uris: Array<string> = await helper.showAssetsCreationDialog([srcUri], [config]);
    return uris.length > 0 ? uris[0] : '';
  }

  private async saveImage(
    ctx: common.UIAbilityContext,
    bytes: Uint8Array,
    ext: string,
    title: string,
  ): Promise<boolean> {
    const tempId: number = ++this.nextTempId;
    const tempPath: string = ctx.cacheDir + '/native-photo-' + String(Date.now()) + '-' + String(tempId) + '.' + ext;
    let helper: photoAccessHelper.PhotoAccessHelper | null = null;
    try {
      const data: ArrayBuffer = this.toArrayBuffer(bytes);
      await this.writeFileChunked(tempPath, data);
      helper = photoAccessHelper.getPhotoAccessHelper(ctx);
      let destUri: string = '';
      try {
        destUri = await this.requestGalleryCreationUri(
          helper,
          fileUri.getUriFromPath(tempPath),
          title,
          ext,
          photoAccessHelper.PhotoType.IMAGE,
        );
      } catch (err) {
        if (this.isUserCancelError(err)) return false;
        if (err instanceof Error) {
          throw err;
        }
        throw new Error(String(err));
      }
      if (typeof destUri !== 'string' || destUri.length === 0) return false;
      await this.writeFileChunked(destUri, data);
      return true;
    } finally {
      if (helper !== null) {
        try { await helper.release(); } catch (_) {}
      }
      try { await fs.unlink(tempPath); } catch (_) {}
    }
  }

  private async shareText(ctx: common.UIAbilityContext, text: string, title: string): Promise<boolean> {
    const sharedData: systemShare.SharedData = new systemShare.SharedData({
      utd: utd.UniformDataType.PLAIN_TEXT,
      content: text,
      title: title,
    });
    const controller: systemShare.ShareController = new systemShare.ShareController(sharedData);
    try {
      await controller.show(ctx, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DEFAULT,
      });
    } catch (err) {
      if (this.isUserCancelError(err)) {
        return false;
      }
      if (err instanceof Error) {
        throw err;
      }
      throw new Error(String(err));
    }
    return true;
  }

  private resolveUtd(extWithDot: string, fallback: string): string {
    if (extWithDot.length > 1) {
      try {
        const resolved: string = utd.getUniformDataTypeByFilenameExtension(extWithDot, fallback);
        if (typeof resolved === 'string' && resolved.length > 0 && !resolved.startsWith('flex.')) {
          return resolved;
        }
      } catch (_) {}
    }
    return fallback;
  }

  private async shareImageBytes(
    ctx: common.UIAbilityContext,
    bytes: Uint8Array,
    ext: string,
    title: string,
  ): Promise<boolean> {
    const tempId: number = ++this.nextTempId;
    const tempPath: string = ctx.cacheDir + '/native-share-' + String(Date.now()) + '-' + String(tempId) + '.' + ext;
    const lease: NativeShareTempLease = new NativeShareTempLease(tempPath, (done: NativeShareTempLease): void => {
      this.activeShareLeases.delete(done);
    });
    this.activeShareLeases.add(lease);
    let handedToSystem: boolean = false;
    try {
      const data: ArrayBuffer = this.toArrayBuffer(bytes);
      await this.writeFileChunked(tempPath, data);
      if (lease.isRemoved()) {
        return false;
      }
      const uri: string = fileUri.getUriFromPath(tempPath);
      const mimeType: string = this.resolveUtd('.' + ext, utd.UniformDataType.IMAGE);
      const sharedData: systemShare.SharedData = new systemShare.SharedData({
        utd: mimeType,
        title: title,
        uri: uri,
        thumbnailUri: uri,
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(sharedData);
      lease.attach(controller);
      try {
        await controller.show(ctx, {
          selectionMode: systemShare.SelectionMode.SINGLE,
          previewMode: systemShare.SharePreviewMode.DETAIL,
        });
      } catch (err) {
        if (this.isUserCancelError(err)) {
          return false;
        }
        if (err instanceof Error) {
          throw err;
        }
        throw new Error(String(err));
      }
      handedToSystem = true;
      return true;
    } finally {
      if (!handedToSystem) {
        lease.remove();
        try { await fs.unlink(tempPath); } catch (_) {}
      }
    }
  }

  private async shareFile(ctx: common.UIAbilityContext, filePath: string, title: string): Promise<boolean> {
    const uri: string = filePath.startsWith('file://') ? filePath : fileUri.getUriFromPath(filePath);
    const slashIndex: number = Math.max(filePath.lastIndexOf('/'), filePath.lastIndexOf('\\'));
    const baseName: string = slashIndex >= 0 ? filePath.substring(slashIndex + 1) : filePath;
    const dotIndex: number = baseName.lastIndexOf('.');
    const extWithDot: string = dotIndex > 0 ? baseName.substring(dotIndex).toLowerCase() : '';
    const dataType: string = this.resolveUtd(extWithDot, utd.UniformDataType.FILE);
    const sharedData: systemShare.SharedData = new systemShare.SharedData({
      utd: dataType,
      title: title,
      uri: uri,
    });
    const controller: systemShare.ShareController = new systemShare.ShareController(sharedData);
    try {
      await controller.show(ctx, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DEFAULT,
      });
    } catch (err) {
      if (this.isUserCancelError(err)) {
        return false;
      }
      if (err instanceof Error) {
        throw err;
      }
      throw new Error(String(err));
    }
    return true;
  }

  private async exportFileWithPicker(
    ctx: common.UIAbilityContext,
    sourcePath: string,
    fileName: string,
    suffix: string,
  ): Promise<boolean> {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    options.fileSuffixChoices = [suffix];
    let targets: Array<string> = [];
    try {
      targets = await documentPicker.save(options);
    } catch (err) {
      if (this.isUserCancelError(err)) return false;
      if (err instanceof Error) {
        throw err;
      }
      throw new Error(String(err));
    }
    if (targets.length === 0) return false;
    let srcFile: fs.File | null = null;
    let targetFile: fs.File | null = null;
    try {
      if (sourcePath.startsWith('file://')) {
        srcFile = await fs.open(sourcePath, fs.OpenMode.READ_ONLY);
      }
      targetFile = await fs.open(
        targets[0],
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC,
      );
      if (srcFile !== null) {
        await fs.copyFile(srcFile.fd, targetFile.fd);
      } else {
        await fs.copyFile(sourcePath, targetFile.fd);
      }
      return true;
    } finally {
      if (srcFile !== null) {
        try { await fs.close(srcFile); } catch (_) {}
      }
      if (targetFile !== null) {
        try { await fs.close(targetFile); } catch (_) {}
      }
    }
  }

  private async saveBytesWithPicker(
    ctx: common.UIAbilityContext,
    bytes: Uint8Array,
    fileName: string,
    suffix: string,
  ): Promise<string | null> {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    options.fileSuffixChoices = [suffix];
    let targets: Array<string> = [];
    try {
      targets = await documentPicker.save(options);
    } catch (err) {
      if (this.isUserCancelError(err)) return null;
      if (err instanceof Error) {
        throw err;
      }
      throw new Error(String(err));
    }
    if (targets.length === 0 || targets[0].length === 0) return null;
    const data: ArrayBuffer = this.toArrayBuffer(bytes);
    await this.writeFileChunked(targets[0], data);
    return targets[0];
  }

  private toArrayBuffer(bytes: Uint8Array): ArrayBuffer {
    if (bytes.byteOffset === 0 && bytes.byteLength === bytes.buffer.byteLength) {
      return bytes.buffer as ArrayBuffer;
    }
    return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
  }

  private async writeFileChunked(path: string, data: ArrayBuffer): Promise<void> {
    const file: fs.File = await fs.open(
      path,
      fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC,
    );
    try {
      let offset: number = 0;
      while (offset < data.byteLength) {
        const remaining: ArrayBuffer = offset === 0
          ? data
          : data.slice(offset, Math.min(data.byteLength, offset + WRITE_RETRY_BYTES));
        const written: number = await fs.write(file.fd, remaining);
        if (!Number.isInteger(written) || written <= 0 || written > remaining.byteLength) {
          throw new Error('File write incomplete');
        }
        offset += written;
      }
    } finally {
      try { await fs.close(file); } catch (_) {}
    }
  }
}
