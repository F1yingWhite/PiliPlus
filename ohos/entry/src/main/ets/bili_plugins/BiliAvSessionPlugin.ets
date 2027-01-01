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
import lazy { avSession } from '@kit.AVSessionKit';
import lazy { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import lazy { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN: number = 0x0000;
const LOG_TAG: string = 'BiliAvSessionPlugin';
const REQUEST_CODE: number = 26082001;
const METADATA_MAX_CONSECUTIVE_FAILURES: number = 2;
const METADATA_RETRY_BACKOFF_MS: number = 30000;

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
  private creatingGen: number = -1;
  private creatingId: number = 0;
  private clickAgent: WantAgent | null = null;
  private backgroundActive: boolean = false;
  private desiredBackground: boolean = false;
  private activeBackgroundCtx: common.UIAbilityContext | null = null;
  private backgroundTransition: Promise<void> | null = null;
  private sessionGen: number = 0;
  private updateGen: number = 0;
  private bgGen: number = 0;
  private lastMetadataKey: string = '';
  private desiredMetadataKey: string = '';
  private desiredMetadata: avSession.AVMetadata | null = null;
  private metadataTransition: Promise<void> | null = null;
  private failedMetadataKey: string = '';
  private failedMetadataCount: number = 0;
  private failedMetadataUntilMs: number = 0;
  private capSeek: boolean = false;
  private capFastForward: boolean = false;
  private capRewind: boolean = false;
  private capNext: boolean = false;
  private capPrev: boolean = false;
  private detached: boolean = false;

  getUniqueClassName(): string {
    return 'BiliAvSessionPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.detached = false;
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/avsession');
    this.methodChannel.setMethodCallHandler(this);
    this.eventChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/avsession/events');
    this.eventChannel.setStreamHandler(new AvSessionEventHandler((sink: EventSink | null): void => {
      this.eventSink = sink;
    }));
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.detached = true;
    this.methodChannel?.setMethodCallHandler(null);
    this.eventChannel?.setStreamHandler(null);
    this.methodChannel = null;
    this.eventChannel = null;
    this.eventSink = null;
    this.releaseSession().catch((): void => {});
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
    const ctx: common.UIAbilityContext | null = this.activeBackgroundCtx ?? this.abilityContext;
    this.sessionGen++;
    this.updateGen++;
    this.bgGen++;
    this.lastMetadataKey = '';
    this.desiredMetadataKey = '';
    this.desiredMetadata = null;
    this.resetMetadataFailureBackoff();
    this.desiredBackground = false;
    if (ctx !== null && this.backgroundActive) {
      this.backgroundActive = false;
      this.activeBackgroundCtx = null;
      backgroundTaskManager.stopBackgroundRunning(ctx).catch((): void => {});
    }
    const current: avSession.AVSession | null = this.session;
    this.session = null;
    this.resetCapabilities();
    if (current !== null) {
      this.detachSessionListeners(current);
      current.deactivate()
        .catch((): void => {})
        .finally((): void => {
          current.destroy().catch((): void => {});
        });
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
      const buffering: boolean = call.argument('buffering') === true;
      const keepBackground: boolean = call.argument('keepBackground') === true;
      const isLive: boolean = call.argument('isLive') === true;
      const completed: boolean = call.argument('completed') === true;
      const canSkipNext: boolean = call.argument('canSkipNext') === true;
      const canSkipPrev: boolean = call.argument('canSkipPrev') === true;
      this.updateSession(
        assetId,
        title,
        artist,
        mediaImage,
        durationMs,
        positionMs,
        speed,
        playing,
        buffering,
        keepBackground,
        isLive,
        completed,
        canSkipNext,
        canSkipPrev,
      )
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((): void => this.replySuccess(result, false));
      return;
    }

    if (call.method === 'setBackgroundAudio') {
      this.bgGen++;
      const enabled: boolean = call.argument('enabled') === true;
      this.setBackgroundAudio(enabled)
        .then((ok: boolean): void => this.replySuccess(result, ok))
        .catch((): void => this.replySuccess(result, false));
      return;
    }

    if (call.method === 'release') {
      this.releaseSession()
        .then((): void => this.replySuccess(result, null))
        .catch((): void => this.replySuccess(result, null));
      return;
    }

    result.notImplemented();
  }

  private async ensureSession(): Promise<avSession.AVSession | null> {
    if (this.session !== null) return this.session;
    if (this.creating !== null && this.creatingGen === this.sessionGen) {
      return this.creating;
    }
    const ctx: common.UIAbilityContext | null = this.abilityContext;
    if (ctx === null) return null;

    const gen: number = this.sessionGen;
    const attemptId: number = ++this.creatingId;
    const run: Promise<avSession.AVSession | null> = (async (): Promise<avSession.AVSession | null> => {
      let created: avSession.AVSession | null = null;
      try {
        created = await avSession.createAVSession(ctx, 'PiliPlus', 'audio');
        if (gen !== this.sessionGen || this.abilityContext === null) {
          try { await created.destroy(); } catch (_) {}
          return null;
        }
        created.on('play', (): void => this.emitCommand('play'));
        created.on('pause', (): void => this.emitCommand('pause'));
        created.on('stop', (): void => this.emitCommand('stop'));
        const agent: WantAgent | null = await this.ensureClickAgent(ctx);
        if (agent !== null) {
          await created.setLaunchAbility(agent);
        }
        await created.activate();
        if (gen !== this.sessionGen || this.abilityContext === null) {
          this.detachSessionListeners(created);
          try { await created.deactivate(); } catch (_) {}
          try { await created.destroy(); } catch (_) {}
          return null;
        }
        this.session = created;
        this.resetCapabilities();
        this.lastMetadataKey = '';
        this.desiredMetadataKey = '';
        this.desiredMetadata = null;
        this.resetMetadataFailureBackoff();
        return created;
      } catch (err) {
        if (created !== null) {
          this.detachSessionListeners(created);
          try { await created.deactivate(); } catch (_) {}
          try { await created.destroy(); } catch (_) {}
        }
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'createAVSession failed: %{public}s', String(err));
        return null;
      } finally {
        if (this.creatingId === attemptId) {
          this.creating = null;
        }
      }
    })();
    this.creatingGen = gen;
    this.creating = run;
    return run;
  }

  private resetCapabilities(): void {
    this.capSeek = false;
    this.capFastForward = false;
    this.capRewind = false;
    this.capNext = false;
    this.capPrev = false;
  }

  private syncCapabilities(
    session: avSession.AVSession,
    isLive: boolean,
    canSkipPrev: boolean,
    canSkipNext: boolean,
  ): void {
    const wantSeek: boolean = !isLive;
    const wantFastForward: boolean = !isLive;
    const wantRewind: boolean = !isLive;
    const wantNext: boolean = !isLive && canSkipNext;
    const wantPrev: boolean = !isLive && canSkipPrev;

    if (wantSeek !== this.capSeek) {
      try {
        if (wantSeek) {
          session.on('seek', (timeMs: number): void => {
            this.emitCommand('seek', timeMs);
          });
        } else {
          session.off('seek');
        }
        this.capSeek = wantSeek;
      } catch (_) {}
    }

    if (wantFastForward !== this.capFastForward) {
      try {
        if (wantFastForward) {
          session.on('fastForward', (time?: number): void => {
            const deltaMs: number | undefined = time !== undefined && Number.isFinite(time) && time > 0
              ? (time <= 600 ? Math.round(time * 1000) : Math.round(time))
              : undefined;
            this.emitCommand('fastForward', undefined, deltaMs);
          });
        } else {
          session.off('fastForward');
        }
        this.capFastForward = wantFastForward;
      } catch (_) {}
    }

    if (wantRewind !== this.capRewind) {
      try {
        if (wantRewind) {
          session.on('rewind', (time?: number): void => {
            const deltaMs: number | undefined = time !== undefined && Number.isFinite(time) && time > 0
              ? (time <= 600 ? Math.round(time * 1000) : Math.round(time))
              : undefined;
            this.emitCommand('rewind', undefined, deltaMs);
          });
        } else {
          session.off('rewind');
        }
        this.capRewind = wantRewind;
      } catch (_) {}
    }

    if (wantNext !== this.capNext) {
      try {
        if (wantNext) {
          session.on('playNext', (): void => {
            this.emitCommand('next');
          });
        } else {
          session.off('playNext');
        }
        this.capNext = wantNext;
      } catch (_) {}
    }

    if (wantPrev !== this.capPrev) {
      try {
        if (wantPrev) {
          session.on('playPrevious', (): void => {
            this.emitCommand('previous');
          });
        } else {
          session.off('playPrevious');
        }
        this.capPrev = wantPrev;
      } catch (_) {}
    }
  }

  private detachSessionListeners(target: avSession.AVSession): void {
    try { target.off('play'); } catch (_) {}
    try { target.off('pause'); } catch (_) {}
    try { target.off('stop'); } catch (_) {}
    try { target.off('playNext'); } catch (_) {}
    try { target.off('playPrevious'); } catch (_) {}
    try { target.off('seek'); } catch (_) {}
    try { target.off('fastForward'); } catch (_) {}
    try { target.off('rewind'); } catch (_) {}
    this.resetCapabilities();
  }

  private normalizeMediaImage(raw: string): string {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) return '';
    if (trimmed.startsWith('//')) {
      return 'https:' + trimmed;
    }
    if (trimmed.toLowerCase().startsWith('http://')) {
      return 'https://' + trimmed.substring(7);
    }
    return trimmed;
  }

  private resetMetadataFailureBackoff(): void {
    this.failedMetadataKey = '';
    this.failedMetadataCount = 0;
    this.failedMetadataUntilMs = 0;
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
    buffering: boolean,
    keepBackground: boolean,
    isLive: boolean,
    completed: boolean,
    canSkipNext: boolean,
    canSkipPrev: boolean,
  ): Promise<boolean> {
    const reqGen: number = ++this.updateGen;
    const bgReqGen: number = ++this.bgGen;
    const gen: number = this.sessionGen;
    const session: avSession.AVSession | null = await this.ensureSession();
    if (session === null) return false;
    if (reqGen !== this.updateGen || gen !== this.sessionGen || this.session !== session) return true;

    this.syncCapabilities(session, isLive, canSkipPrev, canSkipNext);

    const normalizedMediaImage: string = this.normalizeMediaImage(mediaImage);
    const effectiveDurationMs: number = !isLive && durationMs > 0 ? durationMs : 0;
    // Only push AVMetadata when asset/title/artist/cover/duration/live/skip flags
    // actually change so 1Hz position updates do not re-fetch cover art or spam AVSession IPC.
    const metadataKey: string =
      `${assetId}\u0000${title}\u0000${artist}\u0000${normalizedMediaImage}\u0000${effectiveDurationMs}\u0000${isLive ? '1' : '0'}\u0000${canSkipPrev ? '1' : '0'}\u0000${canSkipNext ? '1' : '0'}`;
    const metadata: avSession.AVMetadata = {
      assetId: assetId,
      title: title,
      artist: artist,
      mediaImage: normalizedMediaImage.length > 0 ? normalizedMediaImage : undefined,
      duration: effectiveDurationMs > 0 ? effectiveDurationMs : undefined,
      skipIntervals: isLive ? undefined : avSession.SkipIntervals.SECONDS_10,
      previousAssetId: !isLive && canSkipPrev ? 'prev' : undefined,
      nextAssetId: !isLive && canSkipNext ? 'next' : undefined,
    };
    await this.syncMetadata(session, gen, metadataKey, metadata);

    if (reqGen !== this.updateGen || gen !== this.sessionGen || this.session !== session) return true;

    const playbackStateValue: avSession.PlaybackState = completed
      ? avSession.PlaybackState.PLAYBACK_STATE_COMPLETED
      : (buffering && playing
        ? avSession.PlaybackState.PLAYBACK_STATE_BUFFERING
        : (playing
          ? avSession.PlaybackState.PLAYBACK_STATE_PLAY
          : avSession.PlaybackState.PLAYBACK_STATE_PAUSE));
    const playbackState: avSession.AVPlaybackState = isLive
      ? {
          state: playbackStateValue,
          speed: speed,
        }
      : {
          state: playbackStateValue,
          speed: speed,
          position: {
            elapsedTime: positionMs,
            updateTime: Date.now(),
          },
        };
    try {
      await session.setAVPlaybackState(playbackState);
    } catch (_) {}

    if (reqGen !== this.updateGen || gen !== this.sessionGen || this.session !== session) return true;
    if (bgReqGen === this.bgGen) {
      await this.setBackgroundAudio(keepBackground && playing);
    }
    return true;
  }

  private async syncMetadata(
    session: avSession.AVSession,
    gen: number,
    metadataKey: string,
    metadata: avSession.AVMetadata,
  ): Promise<void> {
    if (gen !== this.sessionGen || this.session !== session) return;
    if (metadataKey !== this.failedMetadataKey) {
      this.resetMetadataFailureBackoff();
    }
    this.desiredMetadataKey = metadataKey;
    this.desiredMetadata = metadata;
    if (this.desiredMetadataKey === this.lastMetadataKey) {
      return;
    }
    if (
      this.desiredMetadataKey === this.failedMetadataKey &&
      Date.now() < this.failedMetadataUntilMs
    ) {
      return;
    }
    while (this.metadataTransition !== null) {
      await this.metadataTransition;
    }
    if (gen !== this.sessionGen || this.session !== session) return;
    if (this.desiredMetadata === null || this.desiredMetadataKey === this.lastMetadataKey) {
      return;
    }
    if (
      this.desiredMetadataKey === this.failedMetadataKey &&
      Date.now() < this.failedMetadataUntilMs
    ) {
      return;
    }
    const run: Promise<void> = (async (): Promise<void> => {
      while (
        gen === this.sessionGen &&
        this.session === session &&
        this.desiredMetadata !== null &&
        this.desiredMetadataKey !== this.lastMetadataKey
      ) {
        const targetKey: string = this.desiredMetadataKey;
        const targetMetadata: avSession.AVMetadata = this.desiredMetadata;
        if (
          targetKey === this.failedMetadataKey &&
          Date.now() < this.failedMetadataUntilMs
        ) {
          break;
        }
        try {
          const rawMediaImage: image.PixelMap | string | undefined = targetMetadata.mediaImage;
          const mediaUri: string = typeof rawMediaImage === 'string' ? rawMediaImage : '';
          const isLocalCover: boolean = mediaUri.startsWith('file://') || mediaUri.startsWith('/');
          if (isLocalCover) {
            let localPath: string = mediaUri;
            if (mediaUri.startsWith('file://')) {
              const lowerUri: string = localPath.toLowerCase();
              if (lowerUri.startsWith('file://localhost/')) {
                localPath = localPath.substring('file://localhost'.length);
              } else if (lowerUri === 'file://localhost' || lowerUri.startsWith('file://localhost?') || lowerUri.startsWith('file://localhost#')) {
                localPath = '';
              } else {
                localPath = localPath.substring('file://'.length);
              }
              const queryIdx: number = localPath.indexOf('?');
              if (queryIdx >= 0) {
                localPath = localPath.substring(0, queryIdx);
              }
              const hashIdx: number = localPath.indexOf('#');
              if (hashIdx >= 0) {
                localPath = localPath.substring(0, hashIdx);
              }
              try {
                localPath = decodeURIComponent(localPath);
              } catch (_) {}
            }
            let imageSource: image.ImageSource | null | undefined = null;
            let pixelMap: image.PixelMap | null = null;
            try {
              if (localPath.length > 0) {
                try {
                  imageSource = image.createImageSource(localPath);
                  if (imageSource !== null && imageSource !== undefined) {
                    const decodingOptions: image.DecodingOptions = {
                      desiredSize: { width: 256, height: 256 },
                    };
                    pixelMap = await imageSource.createPixelMap(decodingOptions);
                  }
                } catch (err) {
                  hilog.warn(LOG_DOMAIN, LOG_TAG, 'local cover decode failed: %{public}s', String(err));
                  pixelMap = null;
                }
              }
              if (gen !== this.sessionGen || this.session !== session) {
                break;
              }
              const metaToApply: avSession.AVMetadata = {
                assetId: targetMetadata.assetId,
                title: targetMetadata.title,
                artist: targetMetadata.artist,
                mediaImage: pixelMap !== null ? pixelMap : undefined,
                duration: targetMetadata.duration,
                skipIntervals: targetMetadata.skipIntervals,
                previousAssetId: targetMetadata.previousAssetId,
                nextAssetId: targetMetadata.nextAssetId,
              };
              await session.setAVMetadata(metaToApply);
              if (gen === this.sessionGen && this.session === session) {
                this.lastMetadataKey = targetKey;
                this.resetMetadataFailureBackoff();
              }
            } finally {
              if (pixelMap !== null) {
                try { await pixelMap.release().catch((): void => {}); } catch (_) {}
              }
              if (imageSource !== null && imageSource !== undefined) {
                try { await imageSource.release().catch((): void => {}); } catch (_) {}
              }
            }
          } else {
            try {
              await session.setAVMetadata(targetMetadata);
            } catch (remoteErr) {
              if (
                targetMetadata.mediaImage !== undefined &&
                gen === this.sessionGen &&
                this.session === session
              ) {
                hilog.warn(
                  LOG_DOMAIN,
                  LOG_TAG,
                  'setAVMetadata with remote cover failed; retrying without cover: %{public}s',
                  String(remoteErr),
                );
                const fallbackMetadata: avSession.AVMetadata = {
                  assetId: targetMetadata.assetId,
                  title: targetMetadata.title,
                  artist: targetMetadata.artist,
                  mediaImage: undefined,
                  duration: targetMetadata.duration,
                  skipIntervals: targetMetadata.skipIntervals,
                  previousAssetId: targetMetadata.previousAssetId,
                  nextAssetId: targetMetadata.nextAssetId,
                };
                await session.setAVMetadata(fallbackMetadata);
              } else {
                if (remoteErr instanceof Error) {
                  throw remoteErr;
                }
                throw new Error(String(remoteErr));
              }
            }
            if (gen === this.sessionGen && this.session === session) {
              this.lastMetadataKey = targetKey;
              this.resetMetadataFailureBackoff();
            }
          }
        } catch (err) {
          if (gen === this.sessionGen && this.session === session && this.desiredMetadataKey === targetKey) {
            if (this.failedMetadataKey === targetKey) {
              this.failedMetadataCount++;
            } else {
              this.failedMetadataKey = targetKey;
              this.failedMetadataCount = 1;
            }
            if (this.failedMetadataCount >= METADATA_MAX_CONSECUTIVE_FAILURES) {
              this.failedMetadataUntilMs = Date.now() + METADATA_RETRY_BACKOFF_MS;
              hilog.warn(
                LOG_DOMAIN,
                LOG_TAG,
                'setAVMetadata failed %{public}d times; backing off %{public}dms: %{public}s',
                this.failedMetadataCount,
                METADATA_RETRY_BACKOFF_MS,
                String(err),
              );
            }
            break;
          }
        }
      }
    })();
    this.metadataTransition = run;
    try {
      await run;
    } finally {
      if (this.metadataTransition === run) {
        this.metadataTransition = null;
      }
    }
  }

  private async setBackgroundAudio(enabled: boolean): Promise<boolean> {
    this.desiredBackground = enabled;
    while (this.backgroundTransition !== null) {
      await this.backgroundTransition;
    }
    if (this.desiredBackground === this.backgroundActive) {
      return this.backgroundActive === enabled;
    }
    const run: Promise<void> = (async (): Promise<void> => {
      while (this.desiredBackground !== this.backgroundActive) {
        const target: boolean = this.desiredBackground;
        try {
          if (target) {
            const ctx: common.UIAbilityContext | null = this.abilityContext;
            if (ctx === null) break;
            const agent: WantAgent | null = await this.ensureClickAgent(ctx);
            if (agent === null) break;
            if (this.abilityContext !== ctx || !this.desiredBackground) continue;
            await backgroundTaskManager.startBackgroundRunning(
              ctx,
              backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK,
              agent,
            );
            if (this.abilityContext !== ctx || !this.desiredBackground) {
              await backgroundTaskManager.stopBackgroundRunning(ctx).catch((): void => {});
              continue;
            }
            this.backgroundActive = true;
            this.activeBackgroundCtx = ctx;
          } else {
            const stopCtx: common.UIAbilityContext | null = this.activeBackgroundCtx ?? this.abilityContext;
            if (stopCtx === null) {
              this.backgroundActive = false;
              this.activeBackgroundCtx = null;
              break;
            }
            try {
              await backgroundTaskManager.stopBackgroundRunning(stopCtx);
            } finally {
              this.backgroundActive = false;
              this.activeBackgroundCtx = null;
            }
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
    this.updateGen++;
    this.bgGen++;
    this.lastMetadataKey = '';
    this.desiredMetadataKey = '';
    this.desiredMetadata = null;
    this.resetMetadataFailureBackoff();
    const current: avSession.AVSession | null = this.session;
    this.session = null;
    this.resetCapabilities();
    if (current !== null) {
      this.detachSessionListeners(current);
    }
    await this.setBackgroundAudio(false);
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
      const agent: WantAgent = await wantAgent.getWantAgent(info);
      if (this.abilityContext === ctx) {
        this.clickAgent = agent;
      }
      return agent;
    } catch (_) {
      return null;
    }
  }

  private emitCommand(command: string, positionMs?: number, deltaMs?: number): void {
    if (this.eventSink === null) return;
    const payload: Record<string, Object> = { 'command': command };
    if (positionMs !== undefined && Number.isFinite(positionMs)) {
      payload['positionMs'] = Math.max(0, Math.round(positionMs));
    }
    if (deltaMs !== undefined && Number.isFinite(deltaMs) && deltaMs > 0) {
      payload['deltaMs'] = Math.round(deltaMs);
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
