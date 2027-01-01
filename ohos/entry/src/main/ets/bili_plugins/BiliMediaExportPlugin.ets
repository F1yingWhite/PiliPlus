import {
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
import { common } from '@kit.AbilityKit';
import lazy { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import lazy { photoAccessHelper } from '@kit.MediaLibraryKit';
import lazy { systemShare } from '@kit.ShareKit';

const WRITE_RETRY_BYTES: number = 64 * 1024;
const SHARE_CLEANUP_GRACE_MS: number = 10000;
const SHARE_MAX_TTL_MS: number = 5 * 60 * 1000;
const MAX_PICK_TOTAL_BYTES: number = 64 * 1024 * 1024;
const MAX_PICKED_TEMP_FILES: number = 32;

class ShareTempFileLease {
  readonly path: string;
  private removed: boolean = false;
  private timerId: number = -1;
  private maxTtlTimerId: number = -1;
  private controller: systemShare.ShareController | null = null;
  private readonly onDispose: () => void;
  private readonly onFinished: () => void = (): void => {
    this.scheduleCleanup();
  };

  constructor(path: string, onDispose: () => void) {
    this.path = path;
    this.onDispose = onDispose;
    this.maxTtlTimerId = setTimeout((): void => {
      this.remove();
    }, SHARE_MAX_TTL_MS);
  }

  isRemoved(): boolean {
    return this.removed;
  }

  attach(controller: systemShare.ShareController): void {
    if (this.removed) return;
    this.controller = controller;
    try { controller.on('shareCompleted', this.onFinished); } catch (_) {}
    try { controller.on('dismiss', this.onFinished); } catch (_) {}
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
    this.onDispose();
  }
}

export class BiliMediaExportPlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private detached: boolean = false;
  private nextTempId: number = 0;
  private activeLeases: Set<ShareTempFileLease> = new Set<ShareTempFileLease>();
  private pickedTempFiles: Array<string> = [];
  private orphanSweepDone: boolean = false;

  getUniqueClassName(): string {
    return 'BiliMediaExportPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.detached = false;
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/media_export');
    this.methodChannel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.detached = true;
    this.orphanSweepDone = false;
    this.methodChannel?.setMethodCallHandler(null);
    this.methodChannel = null;
    this.clearLeases();
    this.clearPickedTempFiles();
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityContext = binding.getAbility().context;
  }

  onDetachedFromAbility(): void {
    this.abilityContext = null;
    this.clearLeases();
    this.clearPickedTempFiles();
  }

  private clearLeases(): void {
    const leases: Array<ShareTempFileLease> = Array.from(this.activeLeases);
    this.activeLeases.clear();
    for (let i: number = 0; i < leases.length; i++) {
      leases[i].remove();
    }
  }

  private clearPickedTempFiles(): void {
    const files: Array<string> = this.pickedTempFiles;
    this.pickedTempFiles = [];
    for (let i: number = 0; i < files.length; i++) {
      fs.unlink(files[i]).catch((): void => {});
    }
  }

  private prunePickedTempFiles(): void {
    while (this.pickedTempFiles.length > MAX_PICKED_TEMP_FILES) {
      const oldest: string | undefined = this.pickedTempFiles.shift();
      if (oldest !== undefined) {
        fs.unlink(oldest).catch((): void => {});
      }
    }
  }

  private async validateSourceFile(sourcePath: string): Promise<void> {
    if (sourcePath.startsWith('file://')) {
      let srcFile: fs.File | null = null;
      try {
        srcFile = await fs.open(sourcePath, fs.OpenMode.READ_ONLY);
        const st: fs.Stat = await fs.stat(srcFile.fd);
        if (!st.isFile()) {
          throw new Error('Source path is not a regular file');
        }
      } finally {
        if (srcFile !== null) {
          try { await fs.close(srcFile); } catch (_) {}
        }
      }
      return;
    }
    const st: fs.Stat = await fs.stat(sourcePath);
    if (!st.isFile()) {
      throw new Error('Source path is not a regular file');
    }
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

  private async sweepOrphanTempFiles(ctx: common.UIAbilityContext): Promise<void> {
    this.orphanSweepDone = true;
    try {
      const dir: string = ctx.cacheDir;
      const entries: Array<string> = await fs.listFile(dir);
      const cutoffSec: number = Math.floor((Date.now() - SHARE_MAX_TTL_MS) / 1000);
      for (let i: number = 0; i < entries.length; i++) {
        const name: string = entries[i];
        if (
          !name.startsWith('pili-share-') &&
          !name.startsWith('photo-export-') &&
          !name.startsWith('pili-pick-')
        ) {
          continue;
        }
        const fullPath: string = dir + '/' + name;
        try {
          const st: fs.Stat = await fs.stat(fullPath);
          if (st.mtime < cutoffSec) {
            await fs.unlink(fullPath);
          }
        } catch (_) {}
      }
    } catch (_) {}
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method === 'clearPickedTempFiles') {
      this.clearPickedTempFiles();
      this.replySuccess(result, true);
      return;
    }

    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null) {
      if (call.method === 'pickFiles') {
        result.success([]);
      } else if (
        call.method === 'pickDirectory' ||
        call.method === 'saveBytesWithPicker' ||
        call.method === 'saveFileToGallery'
      ) {
        result.success(null);
      } else {
        result.success(false);
      }
      return;
    }

    if (
      !this.orphanSweepDone &&
      (call.method === 'saveFileToGallery' ||
        call.method === 'saveImageToGallery' ||
        call.method === 'shareText' ||
        call.method === 'shareImageBytes' ||
        call.method === 'shareFile' ||
        call.method === 'exportFileWithPicker' ||
        call.method === 'saveBytesWithPicker')
    ) {
      this.sweepOrphanTempFiles(ctx).catch((): void => {});
    }

    if (call.method === 'saveFileToGallery') {
      const sourcePath: string = typeof call.argument('sourcePath') === 'string'
        ? call.argument('sourcePath') as string
        : '';
      const isVideo: boolean = call.argument('isVideo') === true;
      const ext: string = this.sanitizeExtension(
        typeof call.argument('ext') === 'string'
          ? call.argument('ext') as string
          : (isVideo ? 'mp4' : 'png'),
      );
      const title: string = typeof call.argument('title') === 'string' && (call.argument('title') as string).length > 0
        ? call.argument('title') as string
        : 'PiliPlus';
      if (sourcePath.length === 0) {
        result.success(null);
        return;
      }
      this.saveFileToGallery(ctx, sourcePath, ext, title, isVideo)
        .then((savedUri: string | null): void => this.replySuccess(result, savedUri))
        .catch((err: Object): void => this.replyError(result, 'GALLERY_FAILED', String(err)));
      return;
    }

    if (call.method === 'saveImageToGallery') {
      const rawBytes: Object | null | undefined = call.argument('bytes');
      const bytes: Uint8Array | null = rawBytes instanceof Uint8Array ? rawBytes : null;
      const ext: string = this.sanitizeExtension(
        typeof call.argument('ext') === 'string' ? call.argument('ext') as string : 'png',
      );
      const title: string = typeof call.argument('title') === 'string' && (call.argument('title') as string).length > 0
        ? call.argument('title') as string
        : 'PiliPlus';
      if (bytes === null || bytes.byteLength === 0) {
        result.success(false);
        return;
      }
      this.saveImage(ctx, bytes, ext, title)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((err: Object): void => this.replyError(result, 'GALLERY_FAILED', String(err)));
      return;
    }

    if (call.method === 'shareText') {
      const text: string = typeof call.argument('text') === 'string'
        ? call.argument('text') as string
        : '';
      const title: string = typeof call.argument('title') === 'string'
        ? call.argument('title') as string
        : '';
      const description: string = typeof call.argument('description') === 'string'
        ? call.argument('description') as string
        : '';
      if (text.length === 0) {
        result.success(false);
        return;
      }
      this.shareText(ctx, text, title, description)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((err: Object): void => this.replyError(result, 'SHARE_FAILED', String(err)));
      return;
    }

    if (call.method === 'shareImageBytes') {
      const rawBytes: Object | null | undefined = call.argument('bytes');
      const bytes: Uint8Array | null = rawBytes instanceof Uint8Array ? rawBytes : null;
      const ext: string = this.sanitizeExtension(
        typeof call.argument('ext') === 'string' ? call.argument('ext') as string : 'png',
      );
      const title: string = typeof call.argument('title') === 'string' && (call.argument('title') as string).length > 0
        ? call.argument('title') as string
        : '分享图片';
      const description: string = typeof call.argument('description') === 'string'
        ? call.argument('description') as string
        : '';
      if (bytes === null || bytes.byteLength === 0) {
        result.success(false);
        return;
      }
      this.shareImageBytes(ctx, bytes, ext, title, description)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((err: Object): void => this.replyError(result, 'SHARE_FAILED', String(err)));
      return;
    }

    if (call.method === 'shareFile') {
      const filePath: string = typeof call.argument('filePath') === 'string'
        ? call.argument('filePath') as string
        : (typeof call.argument('path') === 'string' ? call.argument('path') as string : '');
      const title: string = typeof call.argument('title') === 'string'
        ? call.argument('title') as string
        : '分享文件';
      if (filePath.length === 0) {
        result.success(false);
        return;
      }
      this.shareFile(ctx, filePath, title)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((err: Object): void => this.replyError(result, 'SHARE_FAILED', String(err)));
      return;
    }

    if (call.method === 'exportFileWithPicker') {
      const sourcePath: string = typeof call.argument('sourcePath') === 'string'
        ? call.argument('sourcePath') as string
        : '';
      const fileName: string = typeof call.argument('fileName') === 'string'
        ? call.argument('fileName') as string
        : 'export.mp4';
      const suffix: string = typeof call.argument('suffix') === 'string'
        ? call.argument('suffix') as string
        : '.mp4';
      if (sourcePath.length === 0) {
        result.success(false);
        return;
      }
      this.exportFile(ctx, sourcePath, fileName, suffix)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((err: Object): void => this.replyError(result, 'EXPORT_FAILED', String(err)));
      return;
    }

    if (call.method === 'saveBytesWithPicker') {
      const rawBytes: Object | null | undefined = call.argument('bytes');
      const bytes: Uint8Array | null = rawBytes instanceof Uint8Array ? rawBytes : null;
      const fileName: string = typeof call.argument('fileName') === 'string'
        ? call.argument('fileName') as string
        : 'export.bin';
      const suffix: string = typeof call.argument('suffix') === 'string'
        ? call.argument('suffix') as string
        : '.bin';
      if (bytes === null) {
        result.success(null);
        return;
      }
      this.saveBytes(ctx, bytes, fileName, suffix)
        .then((savedUri: string | null): void => this.replySuccess(result, savedUri))
        .catch((err: Object): void => this.replyError(result, 'EXPORT_FAILED', String(err)));
      return;
    }

    if (call.method === 'pickFiles') {
      const allowMultiple: boolean = call.argument('allowMultiple') === true;
      const withData: boolean = call.argument('withData') === true;
      const rawType: Object | null | undefined = call.argument('type');
      const fileType: string = typeof rawType === 'string' ? rawType.trim().toLowerCase() : 'any';
      const rawExts: Object | null = call.argument('allowedExtensions');
      const allowedExtensions: Array<string> = [];
      if (Array.isArray(rawExts)) {
        for (let i: number = 0; i < rawExts.length; i++) {
          const item: Object = rawExts[i];
          if (typeof item === 'string' && item.trim().length > 0) {
            const clean: string = item.trim().replace(/^\.+/, '');
            if (clean.length > 0) allowedExtensions.push('.' + clean);
          }
        }
      }
      this.pickFiles(ctx, allowMultiple, withData, allowedExtensions, fileType)
        .then((files: Array<Record<string, Object>>): void => this.replySuccess(result, files))
        .catch((err: Object): void => this.replyError(result, 'PICK_FAILED', String(err)));
      return;
    }

    if (call.method === 'pickDirectory') {
      this.pickDirectory(ctx)
        .then((dirUri: string | null): void => this.replySuccess(result, dirUri))
        .catch((): void => this.replySuccess(result, null));
      return;
    }

    if (call.method === 'addCalendarEvent') {
      result.success(false);
      return;
    }

    result.notImplemented();
  }

  private sanitizeExtension(raw: string): string {
    const cleaned: string = raw.trim().toLowerCase().replace(/^\.+/, '');
    if (/^[a-z0-9]{1,8}$/.test(cleaned)) {
      return cleaned;
    }
    return 'png';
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

  private async saveFileToGallery(
    ctx: common.UIAbilityContext,
    sourcePath: string,
    ext: string,
    title: string,
    isVideo: boolean,
  ): Promise<string | null> {
    await this.validateSourceFile(sourcePath);
    const isFileUri: boolean = sourcePath.startsWith('file://');
    let resolvedExt: string = ext;
    if (!isVideo) {
      let probeFile: fs.File | null = null;
      try {
        probeFile = await fs.open(sourcePath, fs.OpenMode.READ_ONLY);
        const headBuf: ArrayBuffer = new ArrayBuffer(64);
        const n: number = await fs.read(probeFile.fd, headBuf, { offset: 0, length: 64 });
        if (n > 0) {
          resolvedExt = this.detectImageExtension(new Uint8Array(headBuf, 0, n), ext);
        }
      } catch (_) {
      } finally {
        if (probeFile !== null) {
          try { await fs.close(probeFile); } catch (_) {}
        }
      }
    }

    let helper: photoAccessHelper.PhotoAccessHelper | null = null;
    let srcFile: fs.File | null = null;
    let destFile: fs.File | null = null;
    try {
      helper = photoAccessHelper.getPhotoAccessHelper(ctx);
      let destUri: string = '';
      try {
        const srcUri: string = isFileUri ? sourcePath : fileUri.getUriFromPath(sourcePath);
        const photoType: photoAccessHelper.PhotoType = isVideo
          ? photoAccessHelper.PhotoType.VIDEO
          : photoAccessHelper.PhotoType.IMAGE;
        destUri = await this.requestGalleryCreationUri(helper, srcUri, title, resolvedExt, photoType);
      } catch (err) {
        if (this.isUserCancelError(err)) return null;
        if (err instanceof Error) {
          throw err;
        }
        throw new Error(String(err));
      }
      if (typeof destUri !== 'string' || destUri.length === 0) return null;
      if (isFileUri) {
        srcFile = await fs.open(sourcePath, fs.OpenMode.READ_ONLY);
      }
      destFile = await fs.open(
        destUri,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC,
      );
      if (srcFile !== null) {
        await fs.copyFile(srcFile.fd, destFile.fd);
      } else {
        await fs.copyFile(sourcePath, destFile.fd);
      }
      return destUri;
    } finally {
      if (srcFile !== null) {
        try { await fs.close(srcFile); } catch (_) {}
      }
      if (destFile !== null) {
        try { await fs.close(destFile); } catch (_) {}
      }
      if (helper !== null) {
        try { await helper.release(); } catch (_) {}
      }
    }
  }

  private toArrayBuffer(bytes: Uint8Array): ArrayBuffer {
    if (bytes.byteOffset === 0 && bytes.byteLength === bytes.buffer.byteLength) {
      return bytes.buffer as ArrayBuffer;
    }
    return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
  }

  private async writeBytesToPath(path: string, bytes: Uint8Array): Promise<void> {
    const data: ArrayBuffer = this.toArrayBuffer(bytes);
    await this.writeFileChunked(path, data);
  }

  private async saveImage(
    ctx: common.UIAbilityContext,
    bytes: Uint8Array,
    ext: string,
    title: string,
  ): Promise<boolean> {
    const resolvedExt: string = this.detectImageExtension(bytes, ext);
    const tempId: number = ++this.nextTempId;
    const tempPath: string = ctx.cacheDir + '/photo-export-' + String(Date.now()) + '-' + String(tempId) + '.' + resolvedExt;
    let helper: photoAccessHelper.PhotoAccessHelper | null = null;
    let destFile: fs.File | null = null;
    try {
      await this.writeBytesToPath(tempPath, bytes);
      helper = photoAccessHelper.getPhotoAccessHelper(ctx);
      let destUri: string = '';
      try {
        const srcUri: string = fileUri.getUriFromPath(tempPath);
        destUri = await this.requestGalleryCreationUri(
          helper,
          srcUri,
          title,
          resolvedExt,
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
      destFile = await fs.open(
        destUri,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC,
      );
      await fs.copyFile(tempPath, destFile.fd);
      return true;
    } finally {
      if (destFile !== null) {
        try { await fs.close(destFile); } catch (_) {}
      }
      if (helper !== null) {
        try { await helper.release(); } catch (_) {}
      }
      try { await fs.unlink(tempPath); } catch (_) {}
    }
  }

  private detectImageExtension(bytes: Uint8Array, fallbackExt: string): string {
    if (bytes.byteLength >= 8 &&
      bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47) {
      return 'png';
    }
    if (bytes.byteLength >= 6 &&
      bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x38) {
      return 'gif';
    }
    if (bytes.byteLength >= 3 &&
      bytes[0] === 0xFF && bytes[1] === 0xD8 && bytes[2] === 0xFF) {
      return 'jpg';
    }
    if (bytes.byteLength >= 12 &&
      bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
      bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) {
      return 'webp';
    }
    if (bytes.byteLength >= 2 && bytes[0] === 0x42 && bytes[1] === 0x4D) {
      return 'bmp';
    }
    if (bytes.byteLength >= 12 &&
      bytes[4] === 0x66 && bytes[5] === 0x74 && bytes[6] === 0x79 && bytes[7] === 0x70) {
      const brand: string = String.fromCharCode(bytes[8], bytes[9], bytes[10], bytes[11]);
      if (brand === 'avif' || brand === 'avis') return 'avif';
      if (brand === 'heic' || brand === 'heix' || brand === 'mif1' || brand === 'msf1') return 'heic';
    }
    if (bytes.byteLength >= 5) {
      let head: string = '';
      const limit: number = Math.min(bytes.byteLength, 64);
      for (let i: number = 0; i < limit; i++) {
        head += String.fromCharCode(bytes[i]);
      }
      const trimmed: string = head.trimStart().toLowerCase();
      if (trimmed.startsWith('<svg') || (trimmed.startsWith('<?xml') && trimmed.includes('<svg'))) {
        return 'svg';
      }
    }
    return this.sanitizeExtension(fallbackExt);
  }

  private resolveUtd(extWithDot: string, fallback: string): string {
    if (extWithDot.length <= 1) return fallback;
    try {
      const resolved: string = utd.getUniformDataTypeByFilenameExtension(extWithDot, fallback);
      if (typeof resolved === 'string' && resolved.length > 0 && !resolved.startsWith('flex.')) {
        return resolved;
      }
    } catch (_) {}
    return fallback;
  }

  private async shareText(
    ctx: common.UIAbilityContext,
    text: string,
    title: string,
    description: string,
  ): Promise<boolean> {
    const trimmed: string = text.trim();
    const isUrl: boolean = /^https?:\/\//i.test(trimmed);
    const resolvedTitle: string = title.trim().length > 0 ? title.trim() : trimmed;
    const sharedData: systemShare.SharedData = new systemShare.SharedData({
      utd: isUrl ? utd.UniformDataType.HYPERLINK : utd.UniformDataType.PLAIN_TEXT,
      content: text,
      title: resolvedTitle,
      description: description,
    });
    const controller: systemShare.ShareController = new systemShare.ShareController(sharedData);
    try {
      await controller.show(ctx, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: isUrl ? systemShare.SharePreviewMode.DETAIL : systemShare.SharePreviewMode.DEFAULT,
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

  private async shareImageBytes(
    ctx: common.UIAbilityContext,
    bytes: Uint8Array,
    ext: string,
    title: string,
    description: string,
  ): Promise<boolean> {
    const detectedExt: string = this.detectImageExtension(bytes, ext);
    const tempId: number = ++this.nextTempId;
    const tempPath: string = ctx.cacheDir + '/pili-share-' + String(Date.now()) + '-' + String(tempId) + '.' + detectedExt;
    const lease: ShareTempFileLease = new ShareTempFileLease(tempPath, (): void => {
      this.activeLeases.delete(lease);
    });
    this.activeLeases.add(lease);
    let handedToSystem: boolean = false;
    try {
      const data: ArrayBuffer = this.toArrayBuffer(bytes);
      await this.writeFileChunked(tempPath, data);
      if (lease.isRemoved() || this.abilityContext !== ctx) {
        return false;
      }
      const uri: string = fileUri.getUriFromPath(tempPath);
      const mimeType: string = this.resolveUtd('.' + detectedExt, utd.UniformDataType.IMAGE);
      const canThumbnail: boolean = detectedExt !== 'svg' && !(detectedExt === 'gif' && bytes.byteLength > 8 * 1024 * 1024);
      const sharedData: systemShare.SharedData = new systemShare.SharedData({
        utd: mimeType,
        title: title,
        description: description,
        uri: uri,
        thumbnailUri: canThumbnail ? uri : undefined,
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
        // Also unlink directly in case clearLeases() marked lease.removed before writeFileChunked created the file.
        try { await fs.unlink(tempPath); } catch (_) {}
      }
    }
  }

  private async shareFile(
    ctx: common.UIAbilityContext,
    filePath: string,
    title: string,
  ): Promise<boolean> {
    await this.validateSourceFile(filePath);
    const uri: string = filePath.startsWith('file://') ? filePath : fileUri.getUriFromPath(filePath);
    const slashIndex: number = filePath.lastIndexOf('/');
    const baseName: string = slashIndex >= 0 ? filePath.substring(slashIndex + 1) : filePath;
    const dotIndex: number = baseName.lastIndexOf('.');
    const extWithDot: string = dotIndex > 0 ? baseName.substring(dotIndex).toLowerCase() : '';
    const dataType: string = this.resolveUtd(extWithDot, utd.UniformDataType.FILE);
    const isImage: boolean = extWithDot === '.png' || extWithDot === '.jpg' || extWithDot === '.jpeg' ||
      extWithDot === '.webp' || extWithDot === '.gif';
    const sharedData: systemShare.SharedData = new systemShare.SharedData({
      utd: dataType,
      title: title,
      uri: uri,
      thumbnailUri: isImage ? uri : undefined,
    });
    const controller: systemShare.ShareController = new systemShare.ShareController(sharedData);
    try {
      await controller.show(ctx, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: isImage ? systemShare.SharePreviewMode.DETAIL : systemShare.SharePreviewMode.DEFAULT,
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

  private async pickDirectory(ctx: common.UIAbilityContext): Promise<string | null> {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    this.sweepOrphanTempFiles(ctx).catch((): void => {});
    const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    options.maxSelectNumber = 1;
    let uris: Array<string> = [];
    try {
      uris = await documentPicker.select(options);
    } catch (err) {
      if (this.isUserCancelError(err)) return null;
      if (err instanceof Error) {
        throw err;
      }
      throw new Error(String(err));
    }
    if (uris.length === 0 || uris[0].length === 0) {
      return null;
    }
    try {
      const resolvedPath: string = new fileUri.FileUri(uris[0]).path;
      if (resolvedPath.length > 0) {
        return resolvedPath;
      }
    } catch (_) {}
    return uris[0];
  }

  private sliceUtf16Safe(value: string, maxLen: number): string {
    if (value.length <= maxLen) return value;
    let end: number = maxLen;
    if (end > 0) {
      const lastCode: number = value.charCodeAt(end - 1);
      if (lastCode >= 0xD800 && lastCode <= 0xDBFF) {
        end--;
      }
    }
    return value.substring(0, end);
  }

  private sanitizePickFileName(rawName: string): string {
    const cleaned: string = rawName.replace(/[\/\\\0]/g, '_');
    if (cleaned.length === 0 || cleaned === '.' || cleaned === '..') {
      return 'file';
    }
    const maxLen: number = 64;
    if (cleaned.length <= maxLen) {
      return cleaned;
    }
    const lastDot: number = cleaned.lastIndexOf('.');
    if (lastDot > 0 && lastDot < cleaned.length - 1 && cleaned.length - lastDot <= 16) {
      const ext: string = cleaned.substring(lastDot);
      const stem: string = this.sliceUtf16Safe(cleaned, maxLen - ext.length);
      return (stem.length > 0 ? stem : 'file') + ext;
    }
    const truncated: string = this.sliceUtf16Safe(cleaned, maxLen);
    return truncated.length > 0 ? truncated : 'file';
  }

  private resolveFileTypeSuffixFilters(fileType: string): Array<string> {
    if (fileType === 'image') {
      return ['.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp', '.heic', '.heif', '.avif'];
    }
    if (fileType === 'video') {
      return ['.mp4', '.mkv', '.mov', '.webm', '.m4v', '.avi', '.flv', '.ts', '.3gp'];
    }
    if (fileType === 'audio') {
      return ['.mp3', '.m4a', '.aac', '.flac', '.wav', '.ogg', '.opus', '.wma', '.amr'];
    }
    if (fileType === 'media') {
      return [
        '.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp', '.heic', '.heif', '.avif',
        '.mp4', '.mkv', '.mov', '.webm', '.m4v', '.avi', '.flv', '.ts', '.3gp',
      ];
    }
    return [];
  }

  private async pickFiles(
    ctx: common.UIAbilityContext,
    allowMultiple: boolean,
    withData: boolean,
    allowedExtensions: Array<string>,
    fileType: string,
  ): Promise<Array<Record<string, Object>>> {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    this.sweepOrphanTempFiles(ctx).catch((): void => {});
    const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    options.maxSelectNumber = allowMultiple ? 20 : 1;
    const effectiveFilters: Array<string> = allowedExtensions.length > 0
      ? allowedExtensions
      : this.resolveFileTypeSuffixFilters(fileType);
    if (effectiveFilters.length > 0) {
      options.fileSuffixFilters = effectiveFilters;
    }
    let uris: Array<string> = [];
    try {
      uris = await documentPicker.select(options);
    } catch (err) {
      if (this.isUserCancelError(err)) return [];
      if (err instanceof Error) {
        throw err;
      }
      throw new Error(String(err));
    }
    const out: Array<Record<string, Object>> = [];
    const createdPaths: Array<string> = [];
    let totalDataBytes: number = 0;
    try {
      for (let i: number = 0; i < uris.length; i++) {
        const rawUri: string = uris[i];
        if (rawUri.length === 0) continue;
        let fileName: string = 'file';
        try {
          const uriObj: fileUri.FileUri = new fileUri.FileUri(rawUri);
          if (uriObj.name.length > 0) fileName = uriObj.name;
        } catch (_) {
          const idx: number = rawUri.lastIndexOf('/');
          if (idx >= 0 && idx + 1 < rawUri.length) {
            try { fileName = decodeURIComponent(rawUri.substring(idx + 1)); } catch (_) {
              fileName = rawUri.substring(idx + 1);
            }
          }
        }
        const safeName: string = this.sanitizePickFileName(fileName);
        const tempId: number = ++this.nextTempId;
        const destPath: string = ctx.cacheDir + '/pili-pick-' + String(Date.now()) + '-' + String(tempId) + '-' + safeName;
        let srcFile: fs.File | null = null;
        let dstFile: fs.File | null = null;
        let fileSize: number = 0;
        let copied: boolean = false;
        try {
          srcFile = await fs.open(rawUri, fs.OpenMode.READ_ONLY);
          const st: fs.Stat = await fs.stat(srcFile.fd);
          fileSize = st.size;
          dstFile = await fs.open(
            destPath,
            fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC,
          );
          await fs.copyFile(srcFile.fd, dstFile.fd);
          copied = true;
          createdPaths.push(destPath);
        } finally {
          if (srcFile !== null) { try { await fs.close(srcFile); } catch (_) {} }
          if (dstFile !== null) { try { await fs.close(dstFile); } catch (_) {} }
          if (!copied) { try { await fs.unlink(destPath); } catch (_) {} }
        }
        const entry: Record<string, Object> = {
          'name': fileName,
          'path': destPath,
          'size': fileSize,
          'identifier': rawUri,
        };
        if (withData && fileSize === 0) {
          entry['bytes'] = new Uint8Array(0);
        } else if (
          withData &&
          fileSize > 0 &&
          totalDataBytes + fileSize <= MAX_PICK_TOTAL_BYTES
        ) {
          let rf: fs.File | null = null;
          try {
            rf = await fs.open(destPath, fs.OpenMode.READ_ONLY);
            const outBytes: Uint8Array = new Uint8Array(fileSize);
            const chunkSize: number = Math.min(fileSize, 1024 * 1024);
            const chunkBuf: ArrayBuffer = new ArrayBuffer(chunkSize);
            let totalRead: number = 0;
            while (totalRead < fileSize) {
              const toRead: number = Math.min(chunkSize, fileSize - totalRead);
              const n: number = await fs.read(rf.fd, chunkBuf, { offset: totalRead, length: toRead });
              if (n <= 0) break;
              outBytes.set(new Uint8Array(chunkBuf, 0, n), totalRead);
              totalRead += n;
            }
            const actualBytes: Uint8Array = totalRead === fileSize
              ? outBytes
              : outBytes.subarray(0, totalRead);
            entry['bytes'] = actualBytes;
            totalDataBytes += actualBytes.byteLength;
          } finally {
            if (rf !== null) { try { await fs.close(rf); } catch (_) {} }
          }
        }
        out.push(entry);
      }
      if (this.detached || this.abilityContext !== ctx) {
        for (let i: number = 0; i < createdPaths.length; i++) {
          try { await fs.unlink(createdPaths[i]); } catch (_) {}
        }
        return [];
      }
      for (let i: number = 0; i < createdPaths.length; i++) {
        this.pickedTempFiles.push(createdPaths[i]);
      }
      this.prunePickedTempFiles();
      return out;
    } catch (err) {
      for (let i: number = 0; i < createdPaths.length; i++) {
        try { await fs.unlink(createdPaths[i]); } catch (_) {}
      }
      if (err instanceof Error) {
        throw err;
      }
      throw new Error(String(err));
    }
  }

  private async exportFile(
    ctx: common.UIAbilityContext,
    sourcePath: string,
    fileName: string,
    suffix: string,
  ): Promise<boolean> {
    await this.validateSourceFile(sourcePath);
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

  private async saveBytes(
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
          throw new Error('Image/file write incomplete');
        }
        offset += written;
      }
    } finally {
      try { await fs.close(file); } catch (_) {}
    }
  }
}
