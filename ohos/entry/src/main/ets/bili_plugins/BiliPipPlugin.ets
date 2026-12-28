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
import { PiPWindow } from '@kit.ArkUI';

class PipEventHandler implements StreamHandler {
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

export class BiliPipPlugin implements FlutterPlugin, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private eventChannel: EventChannel | null = null;
  private eventSink: EventSink | null = null;

  getUniqueClassName(): string {
    return 'BiliPipPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/pip');
    this.methodChannel.setMethodCallHandler(this);
    this.eventChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/pip/events');
    this.eventChannel.setStreamHandler(new PipEventHandler((sink: EventSink | null): void => {
      this.eventSink = sink;
    }));
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.methodChannel?.setMethodCallHandler(null);
    this.eventChannel?.setStreamHandler(null);
    this.eventSink = null;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method === 'isSupported') {
      let enabled: boolean = false;
      try {
        enabled = PiPWindow.isPiPEnabled();
      } catch (_) {}
      result.success(enabled);
      return;
    }
    if (call.method === 'enterPip') {
      // PiPWindow requires an ArkUI XComponentController; report gracefully when using Flutter Texture surface.
      result.success(false);
      return;
    }
    if (call.method === 'updatePipState' || call.method === 'stopPip') {
      if (call.method === 'stopPip' && this.eventSink !== null) {
        const evt: Record<string, Object> = { 'event': 'closed' };
        this.eventSink.success(evt);
      }
      result.success(null);
      return;
    }
    result.notImplemented();
  }
}
