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
import { common, WantAgent, wantAgent } from '@kit.AbilityKit';
import { avSession } from '@kit.AVSessionKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN: number = 0x0000;
const LOG_TAG: string = 'BiliAvSessionPlugin';
const REQUEST_CODE: number = 26082001;

class AvSessionEventHandler implements StreamHandler {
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

/**
 * Bridges HarmonyOS AVSessionKit + BackgroundTasksKit (audioPlayback) to Flutter.
 * Channel: com.piliplus.harmony/avsession (+ /events for media-center transport callbacks).
 */
export class BiliAvSessionPlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private eventChannel: EventChannel | null = null;
  private eventSink: EventSink | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private session: avSession.AVSession | null = null;
  private creating: Promise<avSession.AVSession | null> | null = null;
  private clickAgent: WantAgent | null = null;
  private backgroundActive: boolean = false;
  private desiredBackground: boolean = false;
  private backgroundTransition: Promise<void> | null = null;
  private sessionGen: number = 0;

  getUniqueClassName(): string {
    return 'BiliAvSessionPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/avsession');
    this.methodChannel.setMethodCallHandler(this);
    this.eventChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/avsession/events');
    this.eventChannel.setStreamHandler(new AvSessionEventHandler((sink: EventSink | null): void => {
      this.eventSink = sink;
    }));
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.methodChannel?.setMethodCallHandler(null);
    this.eventChannel?.setStreamHandler(null);
    this.methodChannel = null;
    this.eventChannel = null;
    this.eventSink = null;
    this.releaseSession().catch((): void => {});
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityContext = binding.getAbility().context;
  }

  onDetachedFromAbility(): void {
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    this.desiredBackground = false;
    if (ctx !== null && this.backgroundActive) {
      this.backgroundActive = false;
      backgroundTaskManager.stopBackgroundRunning(ctx).catch((): void => {});
    }
    this.clickAgent = null;
    this.abilityContext = null;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method === 'updateSession') {
      const assetId: string = this.readString(call.argument('assetId'), 'piliplus_media');
      const title: string = this.readString(call.argument('title'), '');
      const artist: string = this.readString(call.argument('artist'), '');
      const mediaImage: string = this.readString(call.argument('mediaImage'), '');
      const durationMs: number = Math.max(0, Math.round(this.readNumber(call.argument('durationMs'), 0)));
      const positionMs: number = Math.max(0, Math.round(this.readNumber(call.argument('positionMs'), 0)));
      const speed: number = Math.max(0.25, Math.min(4.0, this.readNumber(call.argument('speed'), 1.0)));
      const playing: boolean = call.argument('playing') === true;
      const keepBackground: boolean = call.argument('keepBackground') === true;
      this.updateSession(assetId, title, artist, mediaImage, durationMs, positionMs, speed, playing, keepBackground)
        .then((): void => result.success(true))
        .catch((): void => result.success(false));
      return;
    }

    if (call.method === 'setBackgroundAudio') {
      const enabled: boolean = call.argument('enabled') === true;
      this.setBackgroundAudio(enabled)
        .then((ok: boolean): void => result.success(ok))
        .catch((): void => result.success(false));
      return;
    }

    if (call.method === 'release') {
      this.releaseSession()
        .then((): void => result.success(null))
        .catch((): void => result.success(null));
      return;
    }

    result.notImplemented();
  }

  private async ensureSession(): Promise<avSession.AVSession | null> {
    if (this.session !== null) return this.session;
    if (this.creating !== null) return this.creating;
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null) return null;

    const gen: number = this.sessionGen;
    this.creating = (async (): Promise<avSession.AVSession | null> => {
      try {
        const created: avSession.AVSession = await avSession.createAVSession(ctx, 'PiliPlus', 'audio');
        if (gen !== this.sessionGen || this.abilityContext === null) {
          try { await created.destroy(); } catch (_) {}
          return null;
        }
        created.on('play', (): void => this.emitCommand('play'));
        created.on('pause', (): void => this.emitCommand('pause'));
        created.on('stop', (): void => this.emitCommand('stop'));
        created.on('playNext', (): void => this.emitCommand('next'));
        created.on('playPrevious', (): void => this.emitCommand('previous'));
        created.on('seek', (timeMs: number): void => this.emitCommand('seek', timeMs));
        const agent: WantAgent | null = await this.ensureClickAgent(ctx);
        if (agent !== null) {
          await created.setLaunchAbility(agent);
        }
        await created.activate();
        if (gen !== this.sessionGen || this.abilityContext === null) {
          try { await created.deactivate(); } catch (_) {}
          try { await created.destroy(); } catch (_) {}
          return null;
        }
        this.session = created;
        return created;
      } catch (err) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'createAVSession failed: %{public}s', String(err));
        return null;
      } finally {
        this.creating = null;
      }
    })();
    return this.creating;
  }

  private async updateSession(
    assetId: string,
    title: string,
    artist: string,
    mediaImage: string,
    durationMs: number,
    positionMs: number,
    speed: number,
    playing: boolean,
    keepBackground: boolean,
  ): Promise<void> {
    const session: avSession.AVSession | null = await this.ensureSession();
    if (session === null) return;

    const metadata: avSession.AVMetadata = {
      assetId: assetId,
      title: title,
      artist: artist,
      mediaImage: mediaImage.length > 0 ? mediaImage : undefined,
      duration: durationMs > 0 ? durationMs : undefined,
    };
    try {
      await session.setAVMetadata(metadata);
    } catch (_) {}

    const playbackState: avSession.AVPlaybackState = {
      state: playing ? avSession.PlaybackState.PLAYBACK_STATE_PLAY : avSession.PlaybackState.PLAYBACK_STATE_PAUSE,
      speed: speed,
      position: {
        elapsedTime: positionMs,
        updateTime: Date.now(),
      },
    };
    try {
      await session.setAVPlaybackState(playbackState);
    } catch (_) {}

    await this.setBackgroundAudio(keepBackground && playing);
  }

  private async setBackgroundAudio(enabled: boolean): Promise<boolean> {
    this.desiredBackground = enabled;
    if (this.backgroundTransition !== null) {
      await this.backgroundTransition;
      return this.backgroundActive === enabled;
    }
    const run: Promise<void> = (async (): Promise<void> => {
      while (this.desiredBackground !== this.backgroundActive) {
        const target: boolean = this.desiredBackground;
        const ctx: common.UIAbilityContext | null = this.abilityContext;
        if (ctx === null) break;
        try {
          if (target) {
            const agent: WantAgent | null = await this.ensureClickAgent(ctx);
            if (agent === null) break;
            await backgroundTaskManager.startBackgroundRunning(
              ctx,
              backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK,
              agent,
            );
            this.backgroundActive = true;
          } else {
            await backgroundTaskManager.stopBackgroundRunning(ctx);
            this.backgroundActive = false;
          }
        } catch (err) {
          hilog.warn(LOG_DOMAIN, LOG_TAG, 'backgroundTask toggle failed: %{public}s', String(err));
          break;
        }
      }
    })();
    this.backgroundTransition = run;
    try {
      await run;
    } finally {
      if (this.backgroundTransition === run) {
        this.backgroundTransition = null;
      }
    }
    return this.backgroundActive === enabled;
  }

  private async releaseSession(): Promise<void> {
    this.sessionGen++;
    await this.setBackgroundAudio(false);
    const current: avSession.AVSession | null = this.session;
    this.session = null;
    if (current !== null) {
      try { await current.deactivate(); } catch (_) {}
      try { await current.destroy(); } catch (_) {}
    }
  }

  private async ensureClickAgent(ctx: common.UIAbilityContext): Promise<WantAgent | null> {
    if (this.clickAgent !== null) return this.clickAgent;
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [
          {
            bundleName: ctx.abilityInfo.bundleName,
            abilityName: ctx.abilityInfo.name,
          },
        ],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: REQUEST_CODE,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG],
      };
      this.clickAgent = await wantAgent.getWantAgent(info);
      return this.clickAgent;
    } catch (_) {
      return null;
    }
  }

  private emitCommand(command: string, positionMs?: number): void {
    if (this.eventSink === null) return;
    const payload: Record<string, Object> = { 'command': command };
    if (positionMs !== undefined && Number.isFinite(positionMs)) {
      payload['positionMs'] = Math.max(0, Math.round(positionMs));
    }
    try {
      this.eventSink.success(payload);
    } catch (_) {}
  }

  private readString(value: Object | null | undefined, fallback: string): string {
    return typeof value === 'string' ? value : fallback;
  }

  private readNumber(value: Object | null | undefined, fallback: number): number {
    return typeof value === 'number' && Number.isFinite(value) ? value : fallback;
  }
}
