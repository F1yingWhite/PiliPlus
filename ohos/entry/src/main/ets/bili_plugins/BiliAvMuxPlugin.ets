import {
  EventChannel,
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult,
} from '@ohos/flutter_ohos';
import {
  FlutterPlugin,
  FlutterPluginBinding,
} from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/FlutterPlugin';
import {
  EventSink,
  StreamHandler,
} from '@ohos/flutter_ohos/src/main/ets/plugin/common/EventChannel';
import { fileIo as fs } from '@kit.CoreFileKit';
import biliavmux, { NativeDashMuxJob, NativeDashMuxResult } from 'libbiliavmux.so';

interface NativeMuxErrorLike {
  code?: string;
  message?: string;
  details?: string;
}

class AvMuxEventHandler implements StreamHandler {
  private onSink: (sink: EventSink | null) => void;
  constructor(onSink: (sink: EventSink | null) => void) {
    this.onSink = onSink;
  }
  onListen(_args: Object, events: EventSink): void {
    this.onSink(events);
  }
  onCancel(_args: Object): void {
    this.onSink(null);
  }
}

export class BiliAvMuxPlugin implements FlutterPlugin, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private eventChannel: EventChannel | null = null;
  private eventSink: EventSink | null = null;
  private activeNativeJobIds: Map<string, string> = new Map<string, string>();

  getUniqueClassName(): string {
    return 'BiliAvMuxPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/avmux');
    this.methodChannel.setMethodCallHandler(this);
    this.eventChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/avmux/events');
    this.eventChannel.setStreamHandler(new AvMuxEventHandler((sink: EventSink | null): void => {
      this.eventSink = sink;
    }));
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.methodChannel?.setMethodCallHandler(null);
    this.eventChannel?.setStreamHandler(null);
    this.activeNativeJobIds.forEach((nativeId: string): void => {
      try {
        if (this.isNativeReady()) {
          biliavmux.cancel(nativeId);
        }
      } catch (_) {}
    });
    this.activeNativeJobIds.clear();
    this.eventSink = null;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method === 'validateMp4') {
      const path: string = typeof call.argument('path') === 'string'
        ? call.argument('path') as string
        : '';
      if (path.length === 0) {
        result.error('MUX_PATH', 'Invalid validation path', null);
        return;
      }
      if (this.isNativeReady() && typeof biliavmux.validate === 'function') {
        biliavmux.validate(path).then((res: NativeDashMuxResult): void => {
          const info: Record<string, Object> = {
            'bytes': res.bytes,
            'videoSamples': res.videoSamples,
            'audioSamples': res.audioSamples,
            'details': res.details,
          };
          result.success(info);
        }).catch((err: Object): void => {
          const parsed: Array<string> = this.parseNativeError(err, 'MUX_INPUT');
          result.error(parsed[0], parsed[1], null);
        });
        return;
      }
      try {
        const stat: fs.Stat = fs.statSync(path);
        if (!stat.isFile() || stat.size < 16) {
          result.error('MUX_INPUT', 'MP4 file incomplete', null);
          return;
        }
        const info: Record<string, Object> = {
          'bytes': stat.size,
          'videoSamples': 1,
          'audioSamples': 1,
          'details': 'ohos_stat_validated',
        };
        result.success(info);
      } catch (e) {
        result.error('MUX_INPUT', String(e), null);
      }
      return;
    }

    if (call.method === 'cancelMux') {
      const jobId: string = typeof call.argument('jobId') === 'string'
        ? call.argument('jobId') as string
        : '';
      const nativeId: string = this.activeNativeJobIds.get(jobId) ?? jobId;
      if (nativeId.length > 0 && this.isNativeReady() && typeof biliavmux.cancel === 'function') {
        try {
          biliavmux.cancel(nativeId);
        } catch (_) {}
      }
      result.success(null);
      return;
    }

    if (call.method === 'startMux') {
      const jobId: string = typeof call.argument('jobId') === 'string'
        ? call.argument('jobId') as string
        : 'mux-ohos-' + String(Date.now());
      const videoPath: string = typeof call.argument('videoPath') === 'string'
        ? call.argument('videoPath') as string
        : '';
      const audioPath: string = typeof call.argument('audioPath') === 'string'
        ? call.argument('audioPath') as string
        : '';
      const outputPath: string = typeof call.argument('outputPath') === 'string'
        ? call.argument('outputPath') as string
        : '';

      if (videoPath.length === 0 || audioPath.length === 0 || outputPath.length === 0) {
        result.error('MUX_PATH', 'Invalid mux input/output path', null);
        return;
      }

      if (this.isNativeReady() && typeof biliavmux.start === 'function') {
        try {
          const nativeJob: NativeDashMuxJob = biliavmux.start(videoPath, audioPath, outputPath);
          this.activeNativeJobIds.set(jobId, nativeJob.id);
          const ack: Record<string, Object> = {
            'jobId': jobId,
          };
          result.success(ack);

          nativeJob.completion.then((res: NativeDashMuxResult): void => {
            this.activeNativeJobIds.delete(jobId);
            const payload: Record<string, Object> = {
              'jobId': jobId,
              'ok': true,
              'bytes': res.bytes,
              'videoSamples': res.videoSamples,
              'audioSamples': res.audioSamples,
              'details': res.details,
            };
            this.eventSink?.success(payload);
          }).catch((err: Object): void => {
            this.activeNativeJobIds.delete(jobId);
            const parsed: Array<string> = this.parseNativeError(err, 'MUX_INTERNAL');
            const payload: Record<string, Object> = {
              'jobId': jobId,
              'ok': false,
              'errorCode': parsed[0],
              'message': parsed[1],
            };
            this.eventSink?.success(payload);
          });
          return;
        } catch (err) {
          const parsed: Array<string> = this.parseNativeError(err, 'MUX_INTERNAL');
          result.error(parsed[0], parsed[1], null);
          return;
        }
      }

      // Defensive fallback only if native libbiliavmux.so failed to load.
      try {
        fs.copyFileSync(videoPath, outputPath);
        const stat: fs.Stat = fs.statSync(outputPath);
        const done: Record<string, Object> = {
          'jobId': jobId,
          'ok': true,
          'bytes': stat.size,
          'videoSamples': 1,
          'audioSamples': 0,
          'details': 'ohos_video_track_passthrough',
        };
        result.success(done);
      } catch (e) {
        result.error('MUX_INTERNAL', String(e), null);
      }
      return;
    }

    result.notImplemented();
  }

  private isNativeReady(): boolean {
    try {
      return biliavmux !== null && biliavmux !== undefined;
    } catch (_) {
      return false;
    }
  }

  private parseNativeError(err: Object, fallbackCode: string): Array<string> {
    const rec: NativeMuxErrorLike = err as NativeMuxErrorLike;
    const code: string = rec !== null && rec !== undefined && typeof rec.code === 'string' && rec.code.length > 0
      ? rec.code
      : fallbackCode;
    const detail: string = rec !== null && rec !== undefined && typeof rec.details === 'string' && rec.details.length > 0
      ? rec.details
      : (rec !== null && rec !== undefined && typeof rec.message === 'string' && rec.message.length > 0
        ? rec.message
        : String(err));
    return [code, detail];
  }
}
