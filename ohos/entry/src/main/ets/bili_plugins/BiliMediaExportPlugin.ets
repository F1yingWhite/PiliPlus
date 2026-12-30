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
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { systemShare } from '@kit.ShareKit';

const WRITE_RETRY_BYTES: number = 64 * 1024;
const SHARE_CLEANUP_GRACE_MS: number = 10000;
const SHARE_MAX_TTL_MS: number = 5 * 60 * 1000;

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

  attach(controller: systemShare.ShareController): void {
    this.controller = controller;
    controller.on('shareCompleted', this.onFinished);
    controller.on('dismiss', this.onFinished);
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
    try { fs.unlinkSync(this.path); } catch (_) {}
    this.onDispose();
  }
}

export class BiliMediaExportPlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private nextTempId: number = 0;
  private activeLeases: Set<ShareTempFileLease> = new Set<ShareTempFileLease>();

  getUniqueClassName(): string {
    return 'BiliMediaExportPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/media_export');
    this.methodChannel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.methodChannel?.setMethodCallHandler(null);
    this.methodChannel = null;
    this.clearLeases();
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityContext = binding.getAbility().context;
    this.sweepOrphanTempFiles(this.abilityContext);
  }

  onDetachedFromAbility(): void {
    this.abilityContext = null;
    this.clearLeases();
  }

  private clearLeases(): void {
    const leases: Array<ShareTempFileLease> = Array.from(this.activeLeases);
    this.activeLeases.clear();
    for (let i: number = 0; i < leases.length; i++) {
      leases[i].remove();
    }
  }

  private sweepOrphanTempFiles(ctx: common.UIAbilityContext): void {
    try {
      const dir: string = ctx.cacheDir;
      const entries: Array<string> = fs.listFileSync(dir);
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
          const st: fs.Stat = fs.statSync(fullPath);
          if (st.mtime < cutoffSec) {
            fs.unlinkSync(fullPath);
          }
        } catch (_) {}
      }
    } catch (_) {}
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null) {
      result.success(false);
      return;
    }

    if (call.method === 'saveImageToGallery') {
      const bytes: Uint8Array | null = call.argument('bytes') as Uint8Array | null;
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
        .then((ok: boolean): void => result.success(ok))
        .catch((err: Object): void => result.error('GALLERY_FAILED', String(err), null));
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
        .then((ok: boolean): void => result.success(ok))
        .catch((err: Object): void => result.error('SHARE_FAILED', String(err), null));
      return;
    }

    if (call.method === 'shareImageBytes') {
      const bytes: Uint8Array | null = call.argument('bytes') as Uint8Array | null;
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
        .then((ok: boolean): void => result.success(ok))
        .catch((err: Object): void => result.error('SHARE_FAILED', String(err), null));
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
        .then((ok: boolean): void => result.success(ok))
        .catch((err: Object): void => result.error('SHARE_FAILED', String(err), null));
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
      this.exportFile(ctx, sourcePath, fileName, suffix)
        .then((ok: boolean): void => result.success(ok))
        .catch((err: Object): void => result.error('EXPORT_FAILED', String(err), null));
      return;
    }

    if (call.method === 'saveBytesWithPicker') {
      const bytes: Uint8Array | null = call.argument('bytes') as Uint8Array | null;
      const fileName: string = typeof call.argument('fileName') === 'string'
        ? call.argument('fileName') as string
        : 'export.bin';
      const suffix: string = typeof call.argument('suffix') === 'string'
        ? call.argument('suffix') as string
        : '.bin';
      if (bytes === null) {
        result.success(false);
        return;
      }
      this.saveBytes(ctx, bytes, fileName, suffix)
        .then((ok: boolean): void => result.success(ok))
        .catch((err: Object): void => result.error('EXPORT_FAILED', String(err), null));
      return;
    }

    if (call.method === 'pickFiles') {
      const allowMultiple: boolean = call.argument('allowMultiple') === true;
      const withData: boolean = call.argument('withData') === true;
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
      this.pickFiles(ctx, allowMultiple, withData, allowedExtensions)
        .then((files: Array<Record<string, Object>>): void => result.success(files))
        .catch((err: Object): void => result.error('PICK_FAILED', String(err), null));
      return;
    }

    if (call.method === 'pickDirectory') {
      this.pickDirectory(ctx)
        .then((dirUri: string | null): void => result.success(dirUri))
        .catch((): void => result.success(null));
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
    try {
      const data: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      await this.writeFileChunked(tempPath, data);
      helper = photoAccessHelper.getPhotoAccessHelper(ctx);
      const destUri: string = await helper.showSingleAssetCreationDialogEx(
        fileUri.getUriFromPath(tempPath),
        {
          title: title,
          fileNameExtension: resolvedExt,
          photoType: photoAccessHelper.PhotoType.IMAGE,
        },
        true,
      );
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
    await controller.show(ctx, {
      selectionMode: systemShare.SelectionMode.SINGLE,
      previewMode: isUrl ? systemShare.SharePreviewMode.DETAIL : systemShare.SharePreviewMode.DEFAULT,
    });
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
      const data: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      await this.writeFileChunked(tempPath, data);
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
      await controller.show(ctx, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DETAIL,
      });
      handedToSystem = true;
      return true;
    } finally {
      if (!handedToSystem) {
        lease.remove();
      }
    }
  }

  private async shareFile(
    ctx: common.UIAbilityContext,
    filePath: string,
    title: string,
  ): Promise<boolean> {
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
    await controller.show(ctx, {
      selectionMode: systemShare.SelectionMode.SINGLE,
      previewMode: isImage ? systemShare.SharePreviewMode.DETAIL : systemShare.SharePreviewMode.DEFAULT,
    });
    return true;
  }

  private async pickDirectory(ctx: common.UIAbilityContext): Promise<string | null> {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    options.selectMode = picker.DocumentSelectMode.FOLDER;
    options.maxSelectNumber = 1;
    const uris: Array<string> = await documentPicker.select(options);
    if (uris.length === 0 || uris[0].length === 0) {
      return null;
    }
    return uris[0];
  }

  private async pickFiles(
    ctx: common.UIAbilityContext,
    allowMultiple: boolean,
    withData: boolean,
    allowedExtensions: Array<string>,
  ): Promise<Array<Record<string, Object>>> {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    options.maxSelectNumber = allowMultiple ? 20 : 1;
    if (allowedExtensions.length > 0) {
      options.fileSuffixFilters = allowedExtensions;
    }
    const uris: Array<string> = await documentPicker.select(options);
    const out: Array<Record<string, Object>> = [];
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
      const safeName: string = fileName.replace(/[\/\\\0]/g, '_');
      const tempId: number = ++this.nextTempId;
      const destPath: string = ctx.cacheDir + '/pili-pick-' + String(Date.now()) + '-' + String(tempId) + '-' + safeName;
      let srcFile: fs.File | null = null;
      let dstFile: fs.File | null = null;
      let fileSize: number = 0;
      try {
        srcFile = fs.openSync(rawUri, fs.OpenMode.READ_ONLY);
        const st: fs.Stat = fs.statSync(srcFile.fd);
        fileSize = st.size;
        dstFile = fs.openSync(
          destPath,
          fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC,
        );
        await fs.copyFile(srcFile.fd, dstFile.fd);
      } finally {
        if (srcFile !== null) { try { fs.closeSync(srcFile); } catch (_) {} }
        if (dstFile !== null) { try { fs.closeSync(dstFile); } catch (_) {} }
      }
      const entry: Record<string, Object> = {
        'name': fileName,
        'path': destPath,
        'size': fileSize,
        'identifier': rawUri,
      };
      if (withData && fileSize > 0 && fileSize <= 64 * 1024 * 1024) {
        let rf: fs.File | null = null;
        try {
          rf = fs.openSync(destPath, fs.OpenMode.READ_ONLY);
          const buf: ArrayBuffer = new ArrayBuffer(fileSize);
          const readLen: number = fs.readSync(rf.fd, buf);
          entry['bytes'] = new Uint8Array(buf, 0, Math.max(0, readLen));
        } finally {
          if (rf !== null) { try { fs.closeSync(rf); } catch (_) {} }
        }
      }
      out.push(entry);
    }
    return out;
  }

  private async exportFile(
    ctx: common.UIAbilityContext,
    sourcePath: string,
    fileName: string,
    suffix: string,
  ): Promise<boolean> {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    options.fileSuffixChoices = [suffix];
    const targets: Array<string> = await documentPicker.save(options);
    if (targets.length === 0) return false;
    const targetFile: fs.File = fs.openSync(
      targets[0],
      fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC,
    );
    try {
      await fs.copyFile(sourcePath, targetFile.fd);
      return true;
    } finally {
      try { fs.closeSync(targetFile); } catch (_) {}
    }
  }

  private async saveBytes(
    ctx: common.UIAbilityContext,
    bytes: Uint8Array,
    fileName: string,
    suffix: string,
  ): Promise<boolean> {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
    const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    options.fileSuffixChoices = [suffix];
    const targets: Array<string> = await documentPicker.save(options);
    if (targets.length === 0) return false;
    const data: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
    await this.writeFileChunked(targets[0], data);
    return true;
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
      try { fs.closeSync(file); } catch (_) {}
    }
  }
}
