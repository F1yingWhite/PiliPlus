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

class ShareTempFileLease {
  readonly path: string;
  private removed: boolean = false;
  private timerId: number = -1;
  private controller: systemShare.ShareController | null = null;
  private readonly onFinished: () => void = (): void => {
    this.scheduleCleanup();
  };

  constructor(path: string) {
    this.path = path;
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
    if (this.controller !== null) {
      try { this.controller.off('shareCompleted', this.onFinished); } catch (_) {}
      try { this.controller.off('dismiss', this.onFinished); } catch (_) {}
      this.controller = null;
    }
    try { fs.unlinkSync(this.path); } catch (_) {}
  }
}

export class BiliMediaExportPlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private nextTempId: number = 0;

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
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityContext = binding.getAbility().context;
  }

  onDetachedFromAbility(): void {
    this.abilityContext = null;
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
    const tempId: number = ++this.nextTempId;
    const tempPath: string = ctx.cacheDir + '/photo-export-' + String(Date.now()) + '-' + String(tempId) + '.' + ext;
    let helper: photoAccessHelper.PhotoAccessHelper | null = null;
    try {
      const data: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      await this.writeFileChunked(tempPath, data);
      helper = photoAccessHelper.getPhotoAccessHelper(ctx);
      const destUri: string = await helper.showSingleAssetCreationDialogEx(
        fileUri.getUriFromPath(tempPath),
        {
          title: title,
          fileNameExtension: ext,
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
    return this.sanitizeExtension(fallbackExt);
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
    const lease: ShareTempFileLease = new ShareTempFileLease(tempPath);
    let handedToSystem: boolean = false;
    try {
      const data: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      await this.writeFileChunked(tempPath, data);
      const uri: string = fileUri.getUriFromPath(tempPath);
      const mimeType: string = utd.getUniformDataTypeByFilenameExtension('.' + detectedExt, utd.UniformDataType.IMAGE);
      const sharedData: systemShare.SharedData = new systemShare.SharedData({
        utd: mimeType,
        title: title,
        description: description,
        uri: uri,
        thumbnailUri: uri,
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
    const dotIndex: number = filePath.lastIndexOf('.');
    const extWithDot: string = dotIndex >= 0 ? filePath.substring(dotIndex).toLowerCase() : '';
    const dataType: string = extWithDot.length > 1
      ? utd.getUniformDataTypeByFilenameExtension(extWithDot, utd.UniformDataType.FILE)
      : utd.UniformDataType.FILE;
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
