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
import type { NativeDashMuxJob, NativeDashMuxResult } from 'libbiliavmux.so';
import lazy biliavmux from 'libbiliavmux.so';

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
  private static readonly MAX_PENDING_EVENTS: number = 32;
  private methodChannel: MethodChannel | null = null;
  private eventChannel: EventChannel | null = null;
  private eventSink: EventSink | null = null;
  private detached: boolean = false;
  private nextValidationSeq: number = 0;
  private activeNativeJobIds: Map<string, string> = new Map<string, string>();
  private activeOutputPaths: Map<string, string> = new Map<string, string>();
  private pendingEvents: Map<string, Record<string, Object>> = new Map<string, Record<string, Object>>();
  private pendingEventIds: Array<string> = [];

  getUniqueClassName(): string {
    return 'BiliAvMuxPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.detached = false;
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/avmux');
    this.methodChannel.setMethodCallHandler(this);
    this.eventChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/avmux/events');
    this.eventChannel.setStreamHandler(new AvMuxEventHandler((sink: EventSink | null): void => {
      this.eventSink = sink;
      if (sink !== null && !this.detached) {
        this.flushPendingEvents();
      }
    }));
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.detached = true;
    this.methodChannel?.setMethodCallHandler(null);
    this.eventChannel?.setStreamHandler(null);
    this.methodChannel = null;
    this.eventChannel = null;
    if (this.activeNativeJobIds.size > 0 && this.isNativeReady()) {
      this.activeNativeJobIds.forEach((nativeId: string): void => {
        try {
          biliavmux.cancel(nativeId);
        } catch (_) {}
      });
    }
    this.activeNativeJobIds.clear();
    this.activeOutputPaths.clear();
    this.pendingEvents.clear();
    this.pendingEventIds = [];
    this.eventSink = null;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (this.detached) {
      result.error('MUX_DETACHED', 'BiliAvMuxPlugin detached', null);
      return;
    }

    if (call.method === 'validateMp4') {
      const path: string = typeof call.argument('path') === 'string'
        ? call.argument('path') as string
        : '';
      if (path.length === 0) {
        result.error('MUX_PATH', 'Invalid validation path', null);
        return;
      }
      if (this.isNativeReady()) {
        if (typeof biliavmux.validateJob === 'function') {
          const rawJobId: Object | null | undefined = call.argument('jobId');
          const jobKey: string = typeof rawJobId === 'string' && rawJobId.length > 0
            ? rawJobId
            : '__validate_' + String(++this.nextValidationSeq);
          if (this.activeNativeJobIds.has(jobKey)) {
            result.error('MUX_BUSY', 'Validation job is already running: ' + jobKey, null);
            return;
          }
          try {
            const nativeJob: NativeDashMuxJob = biliavmux.validateJob(path);
            const currentNativeId: string = nativeJob.id;
            if (currentNativeId.length > 0) {
              this.activeNativeJobIds.set(jobKey, currentNativeId);
            }
            nativeJob.completion.then((res: NativeDashMuxResult): void => {
              if (this.activeNativeJobIds.get(jobKey) === currentNativeId) {
                this.activeNativeJobIds.delete(jobKey);
              }
              if (this.detached) {
                return;
              }
              const info: Record<string, Object> = {
                'bytes': res.bytes,
                'videoSamples': res.videoSamples,
                'audioSamples': res.audioSamples,
                'details': res.details,
              };
              result.success(info);
            }).catch((err: Object): void => {
              if (this.activeNativeJobIds.get(jobKey) === currentNativeId) {
                this.activeNativeJobIds.delete(jobKey);
              }
              if (this.detached) {
                return;
              }
              const parsed: Array<string> = this.parseNativeError(err, 'MUX_INPUT');
              result.error(parsed[0], parsed[1], null);
            });
          } catch (err) {
            const parsed: Array<string> = this.parseNativeError(err, 'MUX_INPUT');
            result.error(parsed[0], parsed[1], null);
          }
          return;
        }
        if (typeof biliavmux.validate === 'function') {
          try {
            biliavmux.validate(path).then((res: NativeDashMuxResult): void => {
              if (this.detached) {
                return;
              }
              const info: Record<string, Object> = {
                'bytes': res.bytes,
                'videoSamples': res.videoSamples,
                'audioSamples': res.audioSamples,
                'details': res.details,
              };
              result.success(info);
            }).catch((err: Object): void => {
              if (this.detached) {
                return;
              }
              const parsed: Array<string> = this.parseNativeError(err, 'MUX_INPUT');
              result.error(parsed[0], parsed[1], null);
            });
          } catch (err) {
            const parsed: Array<string> = this.parseNativeError(err, 'MUX_INPUT');
            result.error(parsed[0], parsed[1], null);
          }
          return;
        }
      }
      fs.stat(path).then((stat: fs.Stat): void => {
        if (this.detached) {
          return;
        }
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
      }).catch((e: Object): void => {
        if (this.detached) {
          return;
        }
        result.error('MUX_INPUT', String(e), null);
      });
      return;
    }

    if (call.method === 'cancelMux') {
      const jobId: string = typeof call.argument('jobId') === 'string'
        ? call.argument('jobId') as string
        : '';
      if (jobId.length > 0) {
        this.removePendingEvent(jobId);
      }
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

      if (this.activeNativeJobIds.has(jobId)) {
        result.error('MUX_BUSY', 'Mux job is already running: ' + jobId, null);
        return;
      }

      const activeOwner: string | undefined = this.activeOutputPaths.get(outputPath);
      if (activeOwner !== undefined) {
        result.error('MUX_BUSY', 'Output path is already in use by job: ' + activeOwner, null);
        return;
      }

      if (this.isNativeReady() && typeof biliavmux.start === 'function') {
        this.removePendingEvent(jobId);
        try {
          const nativeJob: NativeDashMuxJob = biliavmux.start(videoPath, audioPath, outputPath);
          const currentNativeId: string = nativeJob.id;
          this.activeNativeJobIds.set(jobId, currentNativeId);
          this.activeOutputPaths.set(outputPath, jobId);
          const ack: Record<string, Object> = {
            'jobId': jobId,
          };
          result.success(ack);

          nativeJob.completion.then((res: NativeDashMuxResult): void => {
            this.clearActiveJob(jobId, currentNativeId, outputPath);
            if (this.detached) {
              return;
            }
            const payload: Record<string, Object> = {
              'jobId': jobId,
              'ok': true,
              'bytes': res.bytes,
              'videoSamples': res.videoSamples,
              'audioSamples': res.audioSamples,
              'details': res.details,
            };
            this.emitCompletion(jobId, payload);
          }).catch((err: Object): void => {
            this.clearActiveJob(jobId, currentNativeId, outputPath);
            if (this.detached) {
              return;
            }
            const parsed: Array<string> = this.parseNativeError(err, 'MUX_INTERNAL');
            const payload: Record<string, Object> = {
              'jobId': jobId,
              'ok': false,
              'errorCode': parsed[0],
              'message': parsed[1],
            };
            this.emitCompletion(jobId, payload);
          });
          return;
        } catch (err) {
          const parsed: Array<string> = this.parseNativeError(err, 'MUX_INTERNAL');
          result.error(parsed[0], parsed[1], null);
          return;
        }
      }

      result.error('MUX_UNAVAILABLE', 'Native AV muxer is unavailable', null);
      return;
    }

    result.notImplemented();
  }

  private clearActiveJob(jobId: string, nativeId: string, outputPath: string): void {
    if (this.activeNativeJobIds.get(jobId) === nativeId) {
      this.activeNativeJobIds.delete(jobId);
    }
    if (this.activeOutputPaths.get(outputPath) === jobId) {
      this.activeOutputPaths.delete(outputPath);
    }
  }

  private emitCompletion(jobId: string, payload: Record<string, Object>): void {
    if (this.detached) {
      return;
    }
    const sink: EventSink | null = this.eventSink;
    if (sink !== null) {
      try {
        sink.success(payload);
        return;
      } catch (_) {
        this.eventSink = null;
      }
    }
    this.enqueuePendingEvent(jobId, payload);
  }

  private removePendingEvent(jobId: string): void {
    if (!this.pendingEvents.has(jobId)) {
      return;
    }
    this.pendingEvents.delete(jobId);
    const idx: number = this.pendingEventIds.indexOf(jobId);
    if (idx >= 0) {
      this.pendingEventIds.splice(idx, 1);
    }
  }

  private enqueuePendingEvent(jobId: string, payload: Record<string, Object>): void {
    if (this.pendingEvents.has(jobId)) {
      const idx: number = this.pendingEventIds.indexOf(jobId);
      if (idx >= 0) {
        this.pendingEventIds.splice(idx, 1);
      }
    } else if (this.pendingEventIds.length >= BiliAvMuxPlugin.MAX_PENDING_EVENTS) {
      const oldestId: string | undefined = this.pendingEventIds.shift();
      if (oldestId !== undefined) {
        this.pendingEvents.delete(oldestId);
      }
    }
    this.pendingEventIds.push(jobId);
    this.pendingEvents.set(jobId, payload);
  }

  private flushPendingEvents(): void {
    const sink: EventSink | null = this.eventSink;
    if (sink === null || this.detached || this.pendingEventIds.length === 0) {
      return;
    }
    const idsToFlush: Array<string> = this.pendingEventIds.slice();
    this.pendingEventIds = [];
    for (let i: number = 0; i < idsToFlush.length; i++) {
      const jobId: string = idsToFlush[i];
      const payload: Record<string, Object> | undefined = this.pendingEvents.get(jobId);
      if (payload === undefined) {
        continue;
      }
      this.pendingEvents.delete(jobId);
      if (this.detached || this.eventSink !== sink) {
        this.enqueuePendingEvent(jobId, payload);
        continue;
      }
      try {
        sink.success(payload);
      } catch (_) {
        this.eventSink = null;
        this.enqueuePendingEvent(jobId, payload);
      }
    }
  }

  private isNativeReady(): boolean {
    try {
      return biliavmux !== null && biliavmux !== undefined;
    } catch (_) {
      return false;
    }
  }

  private parseNativeError(err: Object, fallbackCode: string): Array<string> {
    if (err === null || err === undefined || typeof err !== 'object') {
      return [fallbackCode, String(err)];
    }
    const rec: NativeMuxErrorLike = err as NativeMuxErrorLike;
    const code: string = typeof rec.code === 'string' && rec.code.length > 0
      ? rec.code
      : fallbackCode;
    const detail: string = typeof rec.details === 'string' && rec.details.length > 0
      ? rec.details
      : (typeof rec.message === 'string' && rec.message.length > 0
        ? rec.message
        : String(err));
    return [code, detail];
  }
}
