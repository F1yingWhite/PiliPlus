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
import {
  SurfaceTextureEntry,
  TextureRegistry,
} from '@ohos/flutter_ohos/src/main/ets/view/TextureRegistry';
import { common } from '@kit.AbilityKit';
import { display, window } from '@kit.ArkUI';
import lazy { audio } from '@kit.AudioKit';
import lazy { media } from '@kit.MediaKit';
import lazy { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import type { MpvCodecCapabilities, MpvEvent, MpvState } from 'libbilimpv.so';
import lazy bilimpv from 'libbilimpv.so';

const LOG_DOMAIN: number = 0x0000;
const LOG_TAG: string = 'BiliPlayerPlugin';
const DEFAULT_SURFACE_WIDTH: number = 1280;
const DEFAULT_SURFACE_HEIGHT: number = 720;
const MPV_ERROR_EVENT_QUEUE_FULL: number = -1;
const MPV_ERROR_UNINITIALIZED: number = -3;
const MPV_ERROR_AO_INIT_FAILED: number = -14;
const MPV_ERROR_VO_INIT_FAILED: number = -15;
const PRELOAD_TTL_MS: number = 45000;
const AV_STALL_TIMEOUT_MS: number = 10000;

class PlayerEventStreamHandler implements StreamHandler {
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

class OpenRequest {
  readonly sourceVersion: number;
  readonly videoCandidates: Array<string>;
  readonly audioCandidates: Array<string>;
  readonly headers: Record<string, string>;
  readonly proxy: string;
  readonly startSeconds: number;
  readonly autoPlay: boolean;
  readonly cacheProfile: string;
  readonly exactStart: boolean;
  readonly hasAudioOnly: boolean;
  readonly audioOnly: boolean;
  readonly hasLavfiComplex: boolean;
  readonly lavfiComplex: string;
  readonly hasVideoRotation: boolean;
  readonly videoRotation: number;
  readonly hintWidth: number;
  readonly hintHeight: number;

  constructor(
    sourceVersion: number,
    videoCandidates: Array<string>,
    audioCandidates: Array<string>,
    headers: Record<string, string>,
    proxy: string,
    startSeconds: number,
    autoPlay: boolean,
    cacheProfile: string,
    exactStart: boolean,
    hasAudioOnly: boolean,
    audioOnly: boolean,
    hasLavfiComplex: boolean,
    lavfiComplex: string,
    hasVideoRotation: boolean,
    videoRotation: number,
    hintWidth: number,
    hintHeight: number,
  ) {
    this.sourceVersion = sourceVersion;
    this.videoCandidates = videoCandidates;
    this.audioCandidates = audioCandidates;
    this.headers = headers;
    this.proxy = proxy;
    this.startSeconds = startSeconds;
    this.autoPlay = autoPlay;
    this.cacheProfile = cacheProfile;
    this.exactStart = exactStart;
    this.hasAudioOnly = hasAudioOnly;
    this.audioOnly = audioOnly;
    this.hasLavfiComplex = hasLavfiComplex;
    this.lavfiComplex = lavfiComplex;
    this.hasVideoRotation = hasVideoRotation;
    this.videoRotation = videoRotation;
    this.hintWidth = hintWidth;
    this.hintHeight = hintHeight;
  }
}

class OhosPreloaderEntry {
  readonly seq: number;
  readonly handle: number;
  readonly videoUrl: string;
  readonly audioUrl: string;
  readonly headersKey: string;
  readonly proxy: string;
  readonly startSeconds: number;
  readonly exactStart: boolean;
  readonly cacheProfile: string;
  readonly hwdecOption: string;
  readonly createdAtMs: number;
  opened: boolean = false;
  failed: boolean = false;
  openPromise: Promise<void> | null = null;
  ttlTimerId: number = -1;

  constructor(
    seq: number,
    handle: number,
    videoUrl: string,
    audioUrl: string,
    headersKey: string,
    proxy: string,
    startSeconds: number,
    exactStart: boolean,
    cacheProfile: string,
    hwdecOption: string,
    createdAtMs: number,
  ) {
    this.seq = seq;
    this.handle = handle;
    this.videoUrl = videoUrl;
    this.audioUrl = audioUrl;
    this.headersKey = headersKey;
    this.proxy = proxy;
    this.startSeconds = startSeconds;
    this.exactStart = exactStart;
    this.cacheProfile = cacheProfile;
    this.hwdecOption = hwdecOption;
    this.createdAtMs = createdAtMs;
  }
}

class OhosPlayerSession {
  readonly sessionId: number;
  readonly textureId: number;
  readonly surfaceId: string;
  readonly textureEntry: SurfaceTextureEntry;
  readonly diagnostics: boolean;

  // Native libbilimpv.so state (primary backend)
  useMpv: boolean = false;
  mpvHandle: number = 0;
  mpvOpened: boolean = false;
  mpvFailedOutput: boolean = false;
  mpvLoadFailed: boolean = false;
  mpvReloadSeq: number = 0;
  mpvExpectedSourceVersion: number = 0;
  mpvAutoPlayDispatched: boolean = false;
  mpvPlayObserved: boolean = false;
  mpvInitPromise: Promise<void> | null = null;
  mpvReleasePromise: Promise<void> | null = null;
  mpvOpenPromise: Promise<void> | null = null;
  mpvFallbackTriggered: boolean = false;
  hadPreviousMedia: boolean = false;
  mpvPlaybackRestartSeen: boolean = false;
  mpvPlaybackRestartAtMs: number = 0;
  awaitingResizeForFirstFrame: boolean = false;
  resizeRequestedAtMs: number = 0;
  resizeAckedAtMs: number = 0;
  startupPollId: number = -1;
  startupPollStartedAtMs: number = 0;
  pendingSeekRequestId: number = 0;
  pendingSeekTargetMs: number = 0;
  pendingSeekAtMs: number = 0;
  pendingSeekPrecise: boolean = false;
  avPendingSeek: boolean = false;
  avAudioPendingSeek: boolean = false;
  avAudioSeekTargetMs: number = 0;
  avAudioSeekAtMs: number = 0;
  // Last values sent to the current native mpvHandle to skip redundant IPC calls.
  mpvSentAudioOnly: boolean = false;
  mpvAudioOnlyActive: boolean = false;
  mpvNativeEof: boolean = false;
  mpvSentLavfiComplex: string = '';
  mpvSentAudioFilter: string = '';
  mpvSentHwdecOption: string = '';
  mpvSentRate: number = 1.0;
  mpvSentVolume: number = 1.0;
  lastCacheProfile: string = 'vod';
  lastExactStart: boolean = false;
  lastHintWidth: number = 0;
  lastHintHeight: number = 0;

  // Surface buffer dimensions tracked for Flutter Texture + captureFrame
  surfaceWidth: number = DEFAULT_SURFACE_WIDTH;
  surfaceHeight: number = DEFAULT_SURFACE_HEIGHT;
  explicitViewportWidth: number = 0;
  explicitViewportHeight: number = 0;

  // AVPlayer fallback state
  videoPlayer: media.AVPlayer | null = null;
  audioPlayer: media.AVPlayer | null = null;
  avReleasePromise: Promise<void> | null = null;
  videoPlayerState: string = 'idle';
  audioPlayerState: string = 'idle';
  videoPrepared: boolean = false;
  audioPrepared: boolean = false;
  audioWaitTimerId: number = -1;
  avStallTimerId: number = -1;
  lastAvTimeUpdateMs: number = -1;
  videoFd: number = -1;
  audioFd: number = -1;
  audioPositionMs: number = 0;
  lastAudioSyncAtMs: number = 0;
  avAudioBuffering: boolean = false;
  avVideoErrorEmitted: boolean = false;
  avAudioErrorEmitted: boolean = false;
  avPausedByInterrupt: boolean = false;
  pausedByAudioSessionDeactivated: boolean = false;
  avDucked: boolean = false;

  // Shared playback state
  sourceVersion: number = 0;
  openEpoch: number = 0;
  pollUntilMs: number = 0;
  audioFilter: string = '';
  lavfiComplex: string = '';
  hwdecOption: string = '';
  width: number = 0;
  height: number = 0;
  rotation: number = 0;
  durationMs: number = 0;
  positionMs: number = 0;
  bufferedMs: number = 0;
  cacheSpeed: number = 0;
  hwdec: string = '';
  droppedFrames: number = 0;
  videoFps: number = 0;
  preloaded: boolean = false;
  firstFrameEmitted: boolean = false;
  paused: boolean = true;
  pendingPauseTarget: boolean | null = null;
  pendingPauseAtMs: number = 0;
  stopped: boolean = false;
  buffering: boolean = false;
  eof: boolean = false;
  loaded: boolean = false;
  audioOnly: boolean = false;
  rate: number = 1.0;
  volume: number = 1.0;
  autoPlay: boolean = true;
  pendingStartMs: number = 0;
  released: boolean = false;
  videoCandidates: Array<string> = [];
  audioCandidates: Array<string> = [];
  videoCandidateIndex: number = 0;
  audioCandidateIndex: number = 0;
  headers: Record<string, string> = {};
  proxy: string = '';
  hasEmittedState: boolean = false;
  lastEmittedSourceVersion: number = -1;
  lastEmittedPosMs: number = -1;
  lastEmittedDurMs: number = -1;
  lastEmittedBufMs: number = -1;
  lastEmittedWidth: number = -1;
  lastEmittedHeight: number = -1;
  lastEmittedRotation: number = -1;
  lastEmittedPaused: boolean = false;
  lastEmittedBuffering: boolean = false;
  lastEmittedEof: boolean = false;
  lastEmittedLoaded: boolean = false;
  lastEmittedRate: number = -1;
  lastEmittedHwdec: string = '';

  constructor(
    sessionId: number,
    textureId: number,
    entry: SurfaceTextureEntry,
    diagnostics: boolean,
  ) {
    this.sessionId = sessionId;
    this.textureId = textureId;
    this.textureEntry = entry;
    this.surfaceId = entry.getSurfaceId().toString();
    this.diagnostics = diagnostics;
  }
}

export class BiliPlayerPlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private eventChannel: EventChannel | null = null;
  private textureRegistry: TextureRegistry | null = null;
  private appContext: common.Context | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private caFilePromise: Promise<string> | null = null;
  private shaderCacheDirPromise: Promise<string> | null = null;
  private cachedShaderCacheDir: string = '';
  private cachedDisplayWidth: number = 0;
  private cachedDisplayHeight: number = 0;
  private cachedDisplayLandscape: boolean = false;
  private displayChangeCallback: ((displayId: number) => void) | null = null;
  private foldDisplayModeCallback: ((mode: display.FoldDisplayMode) => void) | null = null;
  private foregroundRefreshTimer: number = -1;
  private mainWindow: window.Window | null = null;
  private windowSizeChangeCallback: ((size: window.Size) => void) | null = null;
  private cachedWindowWidth: number = 0;
  private cachedWindowHeight: number = 0;
  private audioRoutingManager: audio.AudioRoutingManager | null = null;
  private audioDeviceChangeCallback: ((action: audio.DeviceChangeAction) => void) | null = null;
  private audioSessionManager: audio.AudioSessionManager | null = null;
  private audioSessionDeactivatedCallback: ((event: audio.AudioSessionDeactivatedEvent) => void) | null = null;
  private audioListenersRegistered: boolean = false;
  private eventSink: EventSink | null = null;
  private sessions: Map<number, OhosPlayerSession> = new Map<number, OhosPlayerSession>();
  private mpvHandleToSession: Map<number, OhosPlayerSession> = new Map<number, OhosPlayerSession>();
  private mpvNotifyEnabled: boolean = false;
  private detached: boolean = false;
  private appBackgrounded: boolean = false;
  private preloader: OhosPreloaderEntry | null = null;
  private preloadSeq: number = 0;
  private pendingPreloadUrl: string = '';
  private nextSessionId: number = 1;
  private tickerId: number = -1;
  private tickerIntervalMs: number = 0;
  private nativeMpvAvailable: boolean = true;
  private hevcDecoderUnsupported: boolean = false;

  getUniqueClassName(): string {
    return 'BiliPlayerPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.detached = false;
    this.appContext = binding.getApplicationContext();
    this.textureRegistry = binding.getTextureRegistry();
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/player');
    this.methodChannel.setMethodCallHandler(this);
    this.eventChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/player/events');
    this.eventChannel.setStreamHandler(new PlayerEventStreamHandler((sink: EventSink | null): void => {
      this.eventSink = sink;
    }));
  }

  public trimMemory(): void {
    this.clearPreloader();
  }

  public onAppBackground(): void {
    if (this.detached) return;
    this.appBackgrounded = true;
    if (this.foregroundRefreshTimer !== -1) {
      clearTimeout(this.foregroundRefreshTimer);
      this.foregroundRefreshTimer = -1;
    }
    this.ensureTicker();
  }

  public onAppForeground(): void {
    if (this.detached) return;
    this.appBackgrounded = false;
    this.ensureTicker();
    if (this.foregroundRefreshTimer !== -1) {
      clearTimeout(this.foregroundRefreshTimer);
      this.foregroundRefreshTimer = -1;
    }
    // Wait briefly for Flutter's GpuReclaim onscreen EGL surface restore to settle,
    // then gently poke active mpv sessions via VOCTRL_EXTERNAL_RESIZE so the
    // NativeWindow swapchain refreshes immediately after background / lockscreen.
    this.foregroundRefreshTimer = setTimeout((): void => {
      this.foregroundRefreshTimer = -1;
      if (this.detached) return;
      this.sessions.forEach((session: OhosPlayerSession): void => {
        if (session.released || session.stopped) {
          return;
        }
        if (session.useMpv) {
          if (
            session.mpvHandle <= 0 ||
            !session.mpvOpened ||
            session.mpvFailedOutput ||
            session.audioOnly
          ) {
            return;
          }
          if (session.surfaceWidth > 0 && session.surfaceHeight > 0) {
            try {
              bilimpv.resize(session.mpvHandle, session.surfaceWidth, session.surfaceHeight);
              this.touchSessionPoll(session, 1000);
            } catch (_) {}
          }
          return;
        }
        if (!session.paused && session.videoPrepared && session.videoPlayer !== null) {
          const ap: media.AVPlayer | null = session.audioPlayer;
          if (
            session.videoPlayerState === 'paused' &&
            ap !== null &&
            session.audioPlayerState === 'playing'
          ) {
            session.avAudioBuffering = false;
            this.playPlayerSafe(session, session.videoPlayer);
            this.emitState(session);
          }
          this.clearStaleAvAudioPendingSeek(session);
          if (
            ap !== null &&
            session.audioPrepared &&
            !session.avAudioPendingSeek &&
            Math.abs(session.positionMs - session.audioPositionMs) > 450
          ) {
            const now: number = Date.now();
            if (this.seekPlayerSafe(session, ap, session.positionMs)) {
              session.lastAudioSyncAtMs = now;
              session.avAudioPendingSeek = true;
              session.avAudioSeekTargetMs = session.positionMs;
              session.avAudioSeekAtMs = now;
              session.audioPositionMs = session.positionMs;
            }
          }
        }
      });
    }, 120);
  }

  public setMainWindow(win: window.Window | null): void {
    if (win === this.mainWindow && win !== null) {
      return;
    }
    this.cleanupWindowListener();
    if (win === null || this.detached) {
      this.cachedWindowWidth = 0;
      this.cachedWindowHeight = 0;
      return;
    }
    this.mainWindow = win;
    const initialChanged: boolean = this.refreshCachedWindowDimensions(win);
    const sizeCb: (size: window.Size) => void = (size: window.Size): void => {
      if (this.detached || this.mainWindow !== win) return;
      const nextW: number = Math.round(size.width);
      const nextH: number = Math.round(size.height);
      if (nextW <= 0 || nextH <= 0) return;
      if (nextW === this.cachedWindowWidth && nextH === this.cachedWindowHeight) return;
      this.cachedWindowWidth = nextW;
      this.cachedWindowHeight = nextH;
      this.resyncAllSessionSurfaces();
    };
    this.windowSizeChangeCallback = sizeCb;
    try {
      win.on('windowSizeChange', sizeCb);
    } catch (_) {
      this.windowSizeChangeCallback = null;
    }
    if (initialChanged) {
      this.resyncAllSessionSurfaces();
    }
  }

  private replySuccess(result: MethodResult, value?: Object | null): void {
    if (this.detached) return;
    try {
      result.success(value === undefined ? null : value);
    } catch (_) {}
  }

  private replyError(result: MethodResult, code: string, msg: string): void {
    if (this.detached) return;
    try {
      result.error(code, msg, null);
    } catch (_) {}
  }

  private registerAudioListeners(): void {
    this.unregisterAudioListeners();
    try {
      const audioManager: audio.AudioManager = audio.getAudioManager();
      const routingManager: audio.AudioRoutingManager = audioManager.getRoutingManager();
      const deviceCb: (action: audio.DeviceChangeAction) => void = (action: audio.DeviceChangeAction): void => {
        if (this.detached || action.type !== audio.DeviceChangeType.DISCONNECT) {
          return;
        }
        const descriptors: audio.AudioDeviceDescriptors = action.deviceDescriptors;
        let hasHeadphoneOrBt: boolean = false;
        for (let i: number = 0; i < descriptors.length; i++) {
          const dt: number = Number(descriptors[i].deviceType);
          if (
            dt === Number(audio.DeviceType.WIRED_HEADSET) ||
            dt === Number(audio.DeviceType.WIRED_HEADPHONES) ||
            dt === Number(audio.DeviceType.BLUETOOTH_SCO) ||
            dt === Number(audio.DeviceType.BLUETOOTH_A2DP) ||
            dt === Number(audio.DeviceType.USB_HEADSET) ||
            dt === 25 || // USB_DEVICE / USB-DAC (API 18+)
            dt === 30 || // HEARING_AID (API 20+)
            dt === 31    // NEARLINK / 星闪耳机 (API 20+)
          ) {
            hasHeadphoneOrBt = true;
            break;
          }
        }
        if (hasHeadphoneOrBt) {
          this.pauseActiveSessionsForAudioEvent('headphone_disconnect', true);
        }
      };
      routingManager.on('deviceChange', audio.DeviceFlag.OUTPUT_DEVICES_FLAG, deviceCb);
      this.audioRoutingManager = routingManager;
      this.audioDeviceChangeCallback = deviceCb;
    } catch (err) {
      this.audioRoutingManager = null;
      this.audioDeviceChangeCallback = null;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'audio routing listener unavailable: %{public}s', String(err));
    }

    try {
      const audioManager: audio.AudioManager = audio.getAudioManager();
      if (typeof audioManager.getSessionManager === 'function') {
        const sessionManager: audio.AudioSessionManager = audioManager.getSessionManager();
        const deactivatedCb: (event: audio.AudioSessionDeactivatedEvent) => void =
          (_event: audio.AudioSessionDeactivatedEvent): void => {
            if (this.detached) return;
            this.pauseActiveSessionsForAudioEvent('audio_session_deactivated', false);
          };
        sessionManager.on('audioSessionDeactivated', deactivatedCb);
        this.audioSessionManager = sessionManager;
        this.audioSessionDeactivatedCallback = deactivatedCb;
      }
    } catch (err) {
      this.audioSessionManager = null;
      this.audioSessionDeactivatedCallback = null;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'audio session listener unavailable: %{public}s', String(err));
    }
    this.audioListenersRegistered = true;
  }

  private unregisterAudioListeners(): void {
    this.audioListenersRegistered = false;
    const routingManager: audio.AudioRoutingManager | null = this.audioRoutingManager;
    const deviceCb: ((action: audio.DeviceChangeAction) => void) | null = this.audioDeviceChangeCallback;
    this.audioRoutingManager = null;
    this.audioDeviceChangeCallback = null;
    if (routingManager !== null && deviceCb !== null) {
      try {
        routingManager.off('deviceChange', deviceCb);
      } catch (_) {}
    }

    const sessionManager: audio.AudioSessionManager | null = this.audioSessionManager;
    const deactivatedCb: ((event: audio.AudioSessionDeactivatedEvent) => void) | null =
      this.audioSessionDeactivatedCallback;
    this.audioSessionManager = null;
    this.audioSessionDeactivatedCallback = null;
    if (sessionManager !== null && deactivatedCb !== null) {
      try {
        sessionManager.off('audioSessionDeactivated', deactivatedCb);
      } catch (_) {}
    }
  }

  private pauseActiveSessionsForAudioEvent(reason: string, skipMuted: boolean): void {
    this.sessions.forEach((session: OhosPlayerSession): void => {
      if (session.released || session.paused) return;
      if (skipMuted && session.volume <= 0) return;
      session.paused = true;
      session.pendingPauseTarget = true;
      session.pendingPauseAtMs = Date.now();
      session.autoPlay = false;
      session.avPausedByInterrupt = false;
      session.pausedByAudioSessionDeactivated = reason === 'audio_session_deactivated';
      if (session.useMpv && session.mpvHandle > 0) {
        try {
          bilimpv.pause(session.mpvHandle);
        } catch (_) {}
        if (session.mpvOpened) {
          this.touchSessionPoll(session, 1500);
        }
      } else {
        this.pausePlayers(session);
      }
      this.emitState(session);
      hilog.info(
        LOG_DOMAIN,
        LOG_TAG,
        'Paused session=%{public}d due to %{public}s',
        session.sessionId,
        reason,
      );
    });
  }

  private ensureMpvNotifyRegistered(): void {
    if (this.mpvNotifyEnabled || this.detached) return;
    if (this.isMpvModuleReady() && typeof bilimpv.setNotifyCallback === 'function') {
      try {
        bilimpv.setNotifyCallback((handle: number): void => {
          this.onMpvNotify(handle);
        });
        this.mpvNotifyEnabled = true;
      } catch (err) {
        this.mpvNotifyEnabled = false;
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'bilimpv.setNotifyCallback failed: %{public}s', String(err));
      }
    }
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.detached = true;
    this.appBackgrounded = false;
    if (this.foregroundRefreshTimer !== -1) {
      clearTimeout(this.foregroundRefreshTimer);
      this.foregroundRefreshTimer = -1;
    }
    this.stopTicker();
    this.cleanupWindowListener();
    this.cachedWindowWidth = 0;
    this.cachedWindowHeight = 0;
    this.cleanupDisplayListener();
    this.unregisterAudioListeners();
    if (this.mpvNotifyEnabled) {
      try {
        if (this.isMpvModuleReady() && typeof bilimpv.setNotifyCallback === 'function') {
          bilimpv.setNotifyCallback(null);
        }
      } catch (_) {}
      this.mpvNotifyEnabled = false;
    }
    this.clearPreloader();
    this.mpvHandleToSession.clear();
    this.methodChannel?.setMethodCallHandler(null);
    this.eventChannel?.setStreamHandler(null);
    this.methodChannel = null;
    this.eventChannel = null;
    const ids: Array<number> = Array.from(this.sessions.keys());
    for (let i: number = 0; i < ids.length; i++) {
      this.releaseSession(ids[i]).catch((): void => {});
    }
    this.eventSink = null;
    this.textureRegistry = null;
    this.appContext = null;
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityContext = binding.getAbility().context;
  }

  onDetachedFromAbility(): void {
    this.abilityContext = null;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    const method: string = call.method;
    if (method === 'codecCapabilities') {
      const width: number = this.readNumber(call.argument('width'), 1920);
      const height: number = this.readNumber(call.argument('height'), 1080);
      const frameRate: number = this.readNumber(call.argument('frameRate'), 30);
      this.probeCodecCapabilitiesAsync(width, height, frameRate)
        .then((caps: Record<string, Object>): void => this.replySuccess(result, caps))
        .catch((): void => this.replySuccess(result, this.probeAvPlayerCodecCapabilities(width, height, frameRate)));
      return;
    }

    if (method === 'create') {
      const registry: TextureRegistry | null = this.textureRegistry;
      if (registry === null) {
        result.error('NO_REGISTRY', 'TextureRegistry unavailable', null);
        return;
      }
      const diagnostics: boolean = this.readBool(call.argument('diagnostics'), false);
      let textureId: number = 0;
      let entry: SurfaceTextureEntry;
      try {
        textureId = registry.getTextureId();
        entry = registry.registerTexture(textureId);
      } catch (err) {
        result.error('TEXTURE_FAILED', String(err), null);
        return;
      }
      try {
        registry.setTextureBufferSize(textureId, DEFAULT_SURFACE_WIDTH, DEFAULT_SURFACE_HEIGHT);
      } catch (_) {}
      this.initDisplayDimensions();
      if (!this.audioListenersRegistered) {
        this.registerAudioListeners();
      }
      const sid: number = this.nextSessionId++;
      const session: OhosPlayerSession = new OhosPlayerSession(sid, textureId, entry, diagnostics);
      this.sessions.set(sid, session);

      const initPromise: Promise<void> = this.initMpvForSession(session);
      session.mpvInitPromise = initPromise;
      initPromise.then((): void => {
        if (session.mpvInitPromise === initPromise) {
          session.mpvInitPromise = null;
        }
        if (session.released) {
          this.replyError(result, 'RELEASED', 'Session released during create');
          return;
        }
        const payload: Record<string, Object> = {
          'sessionId': sid,
          'textureId': textureId,
        };
        this.replySuccess(result, payload);
      }).catch((): void => {
        if (session.mpvInitPromise === initPromise) {
          session.mpvInitPromise = null;
        }
        if (session.released) {
          this.replyError(result, 'RELEASED', 'Session released during create');
          return;
        }
        // Fallback cleanly to AVPlayer when libbilimpv initialization fails.
        session.useMpv = false;
        const payload: Record<string, Object> = {
          'sessionId': sid,
          'textureId': textureId,
        };
        this.replySuccess(result, payload);
      });
      return;
    }

    if (method === 'preloadMedia') {
      this.handlePreloadMedia(call, result);
      return;
    }

    if (method === 'cancelPreload') {
      this.clearPreloader();
      result.success(true);
      return;
    }

    const sid: number = this.readNumber(call.argument('sessionId'), 0);
    const session: OhosPlayerSession | undefined = this.sessions.get(sid);

    if (method === 'release') {
      this.releaseSession(sid).then((): void => {
        this.replySuccess(result, null);
      }).catch((): void => {
        this.replySuccess(result, null);
      });
      return;
    }

    if (method === 'updateMediaSession') {
      result.success(null);
      return;
    }

    if (session === undefined || session.released) {
      if (method === 'resize') {
        result.success(null);
        return;
      }
      result.error('NO_SESSION', 'Unknown session ' + String(sid), null);
      return;
    }

    if (method === 'resize') {
      const width: number = Math.round(this.readNumber(call.argument('width'), 0));
      const height: number = Math.round(this.readNumber(call.argument('height'), 0));
      if (width > 0 && height > 0 && width <= 16384 && height <= 16384) {
        session.explicitViewportWidth = width;
        session.explicitViewportHeight = height;
        if (this.applySurfaceSize(session, width, height) && session.useMpv && session.mpvOpened) {
          this.touchSessionPoll(session, 1000);
        }
      }
      result.success(null);
      return;
    }

    if (method === 'open' || method === 'reload') {
      const videoUrl: string = this.readString(call.argument('videoUrl'));
      const audioUrl: string = this.readString(call.argument('audioUrl'));
      const videoBackups: Array<string> = this.readStringList(call.argument('videoBackups'));
      const audioBackups: Array<string> = this.readStringList(call.argument('audioBackups'));
      const headers: Record<string, string> = this.readHeaders(call.argument('headers'));
      const proxy: string = this.readString(call.argument('proxy'));
      const startSec: number = this.readNumber(
        method === 'open' ? call.argument('startSeconds') : call.argument('seconds'),
        0,
      );
      const sourceVersion: number = this.readNumber(
        call.argument('sourceVersion'),
        session.sourceVersion + 1,
      );
      const autoPlay: boolean = this.readBool(call.argument('autoPlay'), true);
      const rawCacheProfile: string = this.readString(call.argument('cacheProfile')).trim().toLowerCase();
      let cacheProfile: string = rawCacheProfile;
      if (cacheProfile !== 'vod' && cacheProfile !== 'live' && cacheProfile !== 'local') {
        cacheProfile = (videoUrl.startsWith('file://') || videoUrl.startsWith('/')) ? 'local' : 'vod';
      }
      const exactStart: boolean = this.readBool(call.argument('exactStart'), method === 'reload');
      const rawAudioOnly: Object | null | undefined = call.argument('audioOnly');
      const hasAudioOnly: boolean = typeof rawAudioOnly === 'boolean';
      const audioOnlyVal: boolean = hasAudioOnly ? this.readBool(rawAudioOnly, false) : session.audioOnly;
      const rawLavfi: Object | null | undefined = call.argument('lavfiComplex');
      const hasLavfiComplex: boolean = typeof rawLavfi === 'string';
      const lavfiVal: string = hasLavfiComplex ? this.readString(rawLavfi) : session.lavfiComplex;
      const rawRotation: Object | null | undefined = call.argument('videoRotation');
      const rotNum: number = this.readNumber(rawRotation, Number.NaN);
      const hasVideoRotation: boolean = Number.isFinite(rotNum);
      let rotationVal: number = session.rotation;
      if (hasVideoRotation) {
        const deg: number = Math.round(rotNum);
        const normalized: number = ((deg % 360) + 360) % 360;
        rotationVal = Math.round(normalized / 90) * 90 % 360;
      }
      const hintWidth: number = Math.max(0, Math.round(this.readNumber(call.argument('hintWidth'), 0)));
      const hintHeight: number = Math.max(0, Math.round(this.readNumber(call.argument('hintHeight'), 0)));
      const videoCandidates: Array<string> = this.mergeCandidates(videoUrl, videoBackups);
      const audioCandidates: Array<string> = this.mergeCandidates(audioUrl, audioBackups);
      const req: OpenRequest = new OpenRequest(
        sourceVersion,
        videoCandidates,
        audioCandidates,
        headers,
        proxy,
        startSec,
        autoPlay,
        cacheProfile,
        exactStart,
        hasAudioOnly,
        audioOnlyVal,
        hasLavfiComplex,
        lavfiVal,
        hasVideoRotation,
        rotationVal,
        hintWidth,
        hintHeight,
      );
      this.openMedia(session, req)
        .then((): void => this.replySuccess(result, null))
        .catch((err: Object): void => {
          this.emitDiscrete(session, 'error', -2, String(err));
          this.replySuccess(result, null);
        });
      return;
    }

    if (method === 'play') {
      const wasEof: boolean = session.eof;
      session.eof = false;
      session.paused = false;
      session.pendingPauseTarget = false;
      session.pendingPauseAtMs = Date.now();
      session.autoPlay = true;
      session.avPausedByInterrupt = false;
      session.pausedByAudioSessionDeactivated = false;
      if (session.useMpv && session.mpvHandle > 0) {
        if (session.loaded) {
          session.mpvAutoPlayDispatched = true;
          try {
            bilimpv.play(session.mpvHandle);
          } catch (_) {}
        } else if (session.mpvLoadFailed && session.videoCandidates.length > 0) {
          session.mpvLoadFailed = false;
          const retrySec: number = (wasEof || session.lastCacheProfile === 'live')
            ? 0
            : (session.positionMs > 100 ? session.positionMs / 1000 : 0);
          const retryReq: OpenRequest = new OpenRequest(
            session.sourceVersion,
            session.videoCandidates.slice(),
            session.audioCandidates.slice(),
            session.headers,
            session.proxy,
            retrySec,
            true,
            session.lastCacheProfile,
            session.lastExactStart,
            false,
            session.audioOnly,
            false,
            session.lavfiComplex,
            false,
            session.rotation,
            session.lastHintWidth,
            session.lastHintHeight,
          );
          this.openMediaMpv(session, retryReq).catch((): void => {});
        }
      } else {
        this.playPlayers(session);
        if (!session.videoPrepared || session.buffering || session.avAudioBuffering) {
          this.armAvStallWatchdog(session, session.sourceVersion, AV_STALL_TIMEOUT_MS);
        }
      }
      this.touchSessionPoll(session, 1500);
      this.emitState(session);
      result.success(null);
      return;
    }

    if (method === 'pause') {
      session.paused = true;
      session.pendingPauseTarget = true;
      session.pendingPauseAtMs = Date.now();
      session.autoPlay = false;
      session.avPausedByInterrupt = false;
      session.pausedByAudioSessionDeactivated = false;
      if (session.useMpv && session.mpvHandle > 0) {
        try {
          bilimpv.pause(session.mpvHandle);
        } catch (_) {}
        if (session.mpvOpened) {
          this.touchSessionPoll(session, 1500);
        }
      } else {
        this.pausePlayers(session);
      }
      this.emitState(session);
      result.success(null);
      return;
    }

    if (method === 'stop') {
      session.openEpoch++;
      session.sourceVersion++;
      session.stopped = true;
      session.paused = true;
      session.pendingPauseTarget = null;
      session.pendingPauseAtMs = 0;
      session.autoPlay = false;
      session.avPausedByInterrupt = false;
      session.pausedByAudioSessionDeactivated = false;
      session.avDucked = false;
      session.explicitViewportWidth = 0;
      session.explicitViewportHeight = 0;
      session.buffering = false;
      session.avAudioBuffering = false;
      session.eof = false;
      session.mpvNativeEof = false;
      session.mpvAudioOnlyActive = false;
      session.loaded = false;
      session.firstFrameEmitted = false;
      session.positionMs = 0;
      session.audioPositionMs = 0;
      session.durationMs = 0;
      session.bufferedMs = 0;
      session.pendingStartMs = 0;
      session.pendingSeekRequestId = 0;
      session.pendingSeekTargetMs = 0;
      session.pendingSeekAtMs = 0;
      session.pendingSeekPrecise = false;
      session.avPendingSeek = false;
      session.avAudioPendingSeek = false;
      session.avAudioSeekTargetMs = 0;
      session.avAudioSeekAtMs = 0;
      session.lastAvTimeUpdateMs = -1;
      this.clearAvStallWatchdog(session);
      this.stopStartupPoll(session);
      if (session.useMpv && session.mpvHandle > 0) {
        try {
          bilimpv.stop(session.mpvHandle);
        } catch (_) {
          try { bilimpv.pause(session.mpvHandle); } catch (_e) {}
        }
        if (session.mpvOpened) {
          this.touchSessionPoll(session, 1000);
        }
      } else {
        this.disposePlayers(session).catch((): void => {});
      }
      this.emitState(session);
      result.success(null);
      return;
    }

    if (method === 'seek') {
      const rawSec: Object | null | undefined = call.argument('seconds');
      const rawPosMs: Object | null | undefined = call.argument('positionMs');
      const sec: number = rawSec !== null && rawSec !== undefined
        ? Math.max(0, this.readNumber(rawSec, 0))
        : Math.max(0, this.readNumber(rawPosMs, 0) / 1000);
      const reqId: number = Math.max(0, Math.round(this.readNumber(call.argument('requestId'), 0)));
      const precise: boolean = this.readBool(call.argument('precise'), false);
      const ms: number = Math.round(sec * 1000);
      session.positionMs = ms;
      session.audioPositionMs = ms;
      session.eof = false;
      session.mpvNativeEof = false;
      if (session.useMpv && session.mpvHandle > 0 && session.mpvOpened && session.loaded) {
        session.pendingSeekRequestId = reqId;
        session.pendingSeekTargetMs = ms;
        session.pendingSeekAtMs = Date.now();
        session.pendingSeekPrecise = precise;
        try {
          bilimpv.seek(session.mpvHandle, sec, reqId, precise);
          this.touchSessionPoll(session, 3000);
        } catch (_) {
          session.pendingSeekRequestId = 0;
          session.pendingSeekAtMs = 0;
          this.emitDiscrete(session, 'seekDone', 0, '', reqId, sec);
        }
      } else if (!session.loaded) {
        session.pendingStartMs = ms;
        session.pendingSeekRequestId = reqId;
        session.pendingSeekTargetMs = ms;
        session.pendingSeekAtMs = Date.now();
        session.pendingSeekPrecise = precise;
        if (!session.useMpv) {
          session.avPendingSeek = true;
        }
      } else {
        session.avPendingSeek = true;
        session.pendingSeekRequestId = reqId;
        session.pendingSeekTargetMs = ms;
        session.pendingSeekAtMs = Date.now();
        const soughtVideo: boolean = this.seekPlayerSafe(session, session.videoPlayer, ms);
        const soughtAudio: boolean = this.seekPlayerSafe(session, session.audioPlayer, ms);
        if (soughtAudio) {
          session.avAudioPendingSeek = true;
          session.avAudioSeekTargetMs = ms;
          session.avAudioSeekAtMs = Date.now();
        }
        if (!soughtVideo) {
          session.avPendingSeek = false;
          session.pendingSeekRequestId = 0;
          session.pendingSeekAtMs = 0;
          this.emitDiscrete(session, 'seekDone', 0, '', reqId, sec);
        }
      }
      result.success(null);
      return;
    }

    if (method === 'setRate') {
      const rate: number = Math.max(0.25, Math.min(4.0, this.readNumber(call.argument('rate'), 1.0)));
      session.rate = rate;
      if (session.useMpv && session.mpvHandle > 0) {
        try {
          bilimpv.rate(session.mpvHandle, rate);
          session.mpvSentRate = rate;
          if (session.mpvOpened) this.touchSessionPoll(session, 1000);
        } catch (_) {}
      } else {
        const speedEnum: media.PlaybackSpeed = this.mapSpeed(rate);
        this.setSpeedSafe(session, session.videoPlayer, speedEnum);
        this.setSpeedSafe(session, session.audioPlayer, speedEnum);
      }
      result.success(null);
      return;
    }

    if (method === 'setVolume') {
      const vol: number = Math.max(0, Math.min(1, this.readNumber(call.argument('volume'), 1.0)));
      session.volume = vol;
      if (session.useMpv && session.mpvHandle > 0) {
        try {
          bilimpv.volume(session.mpvHandle, vol);
          session.mpvSentVolume = vol;
          if (session.mpvOpened) this.touchSessionPoll(session, 1000);
        } catch (_) {}
      } else if (session.audioPlayer !== null) {
        this.setVolumeSafe(session, session.audioPlayer, this.getEffectiveAvVolume(session));
      } else {
        this.setVolumeSafe(session, session.videoPlayer, this.getEffectiveAvVolume(session));
      }
      result.success(null);
      return;
    }

    if (method === 'setAudioOnly') {
      const enabled: boolean = this.readBool(call.argument('enabled'), false);
      session.audioOnly = enabled;
      if (session.useMpv && session.mpvHandle > 0) {
        try {
          bilimpv.audioOnly(session.mpvHandle, enabled);
          session.mpvSentAudioOnly = enabled;
          if (session.mpvOpened) this.touchSessionPoll(session, 1500);
        } catch (_) {}
      }
      // Adjust ticker cadence immediately (1000ms audio-only vs 250ms video).
      this.ensureTicker();
      result.success(null);
      return;
    }

    if (method === 'setVideoRotation') {
      const deg: number = Math.round(this.readNumber(call.argument('degrees'), 0));
      const normalized: number = ((deg % 360) + 360) % 360;
      const snapped: number = Math.round(normalized / 90) * 90 % 360;
      session.rotation = snapped;
      if (session.width > 0 && session.height > 0) {
        if (
          this.syncSurfaceToVideoDimensions(session, session.width, session.height) &&
          session.useMpv &&
          session.mpvOpened
        ) {
          this.touchSessionPoll(session, 1000);
        }
      }
      // Flutter's BiliVideoPlayerView applies RotatedBox(quarterTurns) around Texture(textureId),
      // so do not double-rotate inside mpv's GL output; echo normalized rotation in state.
      this.emitState(session);
      result.success(null);
      return;
    }

    if (method === 'setProperty') {
      const name: string = this.readString(call.argument('name')).trim();
      const value: string = this.readString(call.argument('value'));
      const effectiveValue: string = name === 'hwdec' ? this.normalizeHwdecOption(value) : value;
      if (name === 'af') {
        session.audioFilter = effectiveValue;
      } else if (name === 'lavfi-complex') {
        session.lavfiComplex = effectiveValue;
      } else if (name === 'hwdec') {
        session.hwdecOption = effectiveValue;
      }
      if ((name === 'af' || name === 'lavfi-complex' || name === 'hwdec') && session.useMpv && session.mpvHandle > 0) {
        try {
          if (typeof bilimpv.setProperty === 'function') {
            bilimpv.setProperty(session.mpvHandle, name, effectiveValue);
            if (name === 'af') {
              session.mpvSentAudioFilter = effectiveValue;
            } else if (name === 'lavfi-complex') {
              session.mpvSentLavfiComplex = effectiveValue;
            } else if (name === 'hwdec') {
              session.mpvSentHwdecOption = effectiveValue;
            }
            if (session.mpvOpened) this.touchSessionPoll(session, 1000);
          }
        } catch (_) {}
      }
      result.success(null);
      return;
    }

    if (method === 'captureFrame') {
      this.captureSurfaceFrame(session).then((bytes: Uint8Array | null): void => {
        this.replySuccess(result, bytes);
      }).catch((): void => {
        this.replySuccess(result, null);
      });
      return;
    }

    result.notImplemented();
  }

  private isMpvModuleReady(): boolean {
    if (!this.nativeMpvAvailable) return false;
    try {
      return bilimpv !== null && bilimpv !== undefined && typeof bilimpv.create === 'function';
    } catch (_) {
      this.nativeMpvAvailable = false;
      return false;
    }
  }

  private async ensureCaFile(): Promise<string> {
    if (this.caFilePromise !== null) return this.caFilePromise;
    const promise: Promise<string> = this.extractCaFile();
    this.caFilePromise = promise;
    promise.catch((): void => {
      if (this.caFilePromise === promise) {
        this.caFilePromise = null;
      }
    });
    return promise;
  }

  private async extractCaFile(): Promise<string> {
    const ctx: common.Context | null = this.abilityContext ?? this.appContext;
    if (ctx !== null) {
      const targetPath: string = ctx.filesDir + '/bilimpv-ca-v1.pem';
      try {
        const existing: fs.Stat = await fs.stat(targetPath);
        if (existing.isFile() && existing.size > 1024) {
          return targetPath;
        }
      } catch (_) {}

      let bytes: Uint8Array | null = null;
      if (this.abilityContext !== null) {
        try {
          bytes = await this.abilityContext.resourceManager.getRawFileContent('mpv/cacert.pem');
        } catch (_) {}
      }
      if (bytes === null && this.appContext !== null) {
        try {
          bytes = await this.appContext.resourceManager.getRawFileContent('mpv/cacert.pem');
        } catch (_) {}
      }
      if (bytes !== null && bytes.byteLength > 0) {
        const tmpPath: string = targetPath + '.tmp';
        let file: fs.File;
        try {
          file = await fs.open(
            tmpPath,
            fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE,
          );
        } catch (openErr) {
          throw openErr instanceof Error ? openErr : new Error(String(openErr));
        }
        let writeSucceeded: boolean = false;
        try {
          let offset: number = 0;
          while (offset < bytes.byteLength) {
            const chunk: ArrayBuffer = bytes.buffer.slice(
              bytes.byteOffset + offset,
              bytes.byteOffset + bytes.byteLength,
            );
            const written: number = await fs.write(file.fd, chunk);
            if (written <= 0) {
              throw new Error('Failed to write CA bundle');
            }
            offset += written;
          }
          if (offset !== bytes.byteLength) {
            throw new Error('Incomplete CA bundle write');
          }
          writeSucceeded = true;
        } catch (writeErr) {
          throw writeErr instanceof Error ? writeErr : new Error(String(writeErr));
        } finally {
          try {
            await fs.close(file);
          } catch (_) {}
          if (!writeSucceeded) {
            try { await fs.unlink(tmpPath); } catch (_) {}
          }
        }
        try {
          await fs.rename(tmpPath, targetPath);
        } catch (renameErr) {
          try { await fs.unlink(tmpPath); } catch (_) {}
          throw renameErr instanceof Error ? renameErr : new Error(String(renameErr));
        }
        return targetPath;
      }
    }

    const systemCaCandidates: Array<string> = [
      '/etc/ssl/certs/cacert.pem',
      '/etc/security/certificates/cacert.pem',
    ];
    for (let i: number = 0; i < systemCaCandidates.length; i++) {
      const candidate: string = systemCaCandidates[i];
      try {
        if (await fs.access(candidate)) {
          return candidate;
        }
      } catch (_) {}
    }
    throw new Error('TLS CA bundle unavailable');
  }

  private async ensureShaderCacheDir(): Promise<string> {
    if (this.cachedShaderCacheDir.length > 0) return this.cachedShaderCacheDir;
    if (this.shaderCacheDirPromise !== null) return this.shaderCacheDirPromise;
    const promise: Promise<string> = this.prepareShaderCacheDir();
    this.shaderCacheDirPromise = promise;
    promise.catch((): void => {
      if (this.shaderCacheDirPromise === promise) {
        this.shaderCacheDirPromise = null;
      }
    });
    return promise;
  }

  private async prepareShaderCacheDir(): Promise<string> {
    const ctx: common.Context | null = this.abilityContext ?? this.appContext;
    if (ctx === null) return '';
    const baseDir: string = ctx.cacheDir && ctx.cacheDir.length > 0 ? ctx.cacheDir : ctx.filesDir;
    if (!baseDir || baseDir.length === 0) return '';
    const dirPath: string = baseDir + '/mpv_shaders';
    try {
      const exists: boolean = await fs.access(dirPath);
      if (!exists) {
        await fs.mkdir(dirPath);
      }
      this.cachedShaderCacheDir = dirPath;
      return dirPath;
    } catch (_) {
      try {
        await fs.mkdir(dirPath);
        this.cachedShaderCacheDir = dirPath;
        return dirPath;
      } catch (_e) {
        try {
          const st: fs.Stat = await fs.stat(dirPath);
          if (st.isDirectory()) {
            this.cachedShaderCacheDir = dirPath;
            return dirPath;
          }
        } catch (_e2) {}
      }
    }
    return '';
  }

  private refreshCachedDisplayDimensions(): boolean {
    try {
      const d: display.Display = display.getDefaultDisplaySync();
      const prevW: number = this.cachedDisplayWidth;
      const prevH: number = this.cachedDisplayHeight;
      const prevLandscape: boolean = this.cachedDisplayLandscape;
      if (d.width > 0 && d.height > 0) {
        this.cachedDisplayWidth = d.width;
        this.cachedDisplayHeight = d.height;
        // Derive landscape strictly from active pixel dimensions so landscape-natural
        // tablets (MatePad) and unfolded foldables (Mate X) are not inverted when
        // HarmonyOS reports Orientation.PORTRAIT as their 0-degree natural orientation.
        this.cachedDisplayLandscape = d.width >= d.height;
      }
      return (
        this.cachedDisplayWidth !== prevW ||
        this.cachedDisplayHeight !== prevH ||
        this.cachedDisplayLandscape !== prevLandscape
      );
    } catch (_) {
      return false;
    }
  }

  private refreshCachedWindowDimensions(win: window.Window | null): boolean {
    if (win === null) return false;
    try {
      const props: window.WindowProperties = win.getWindowProperties();
      const rect: window.Rect = props.windowRect;
      const nextW: number = Math.round(rect.width);
      const nextH: number = Math.round(rect.height);
      if (nextW > 0 && nextH > 0) {
        const changed: boolean =
          nextW !== this.cachedWindowWidth || nextH !== this.cachedWindowHeight;
        this.cachedWindowWidth = nextW;
        this.cachedWindowHeight = nextH;
        return changed;
      }
    } catch (_) {}
    return false;
  }

  private cleanupWindowListener(): void {
    const prevWin: window.Window | null = this.mainWindow;
    const prevCb: ((size: window.Size) => void) | null = this.windowSizeChangeCallback;
    this.mainWindow = null;
    this.windowSizeChangeCallback = null;
    this.cachedWindowWidth = 0;
    this.cachedWindowHeight = 0;
    if (prevWin !== null && prevCb !== null) {
      try {
        prevWin.off('windowSizeChange', prevCb);
      } catch (_) {}
    }
  }

  private resyncAllSessionSurfaces(): void {
    this.sessions.forEach((session: OhosPlayerSession): void => {
      if (!session.released) {
        session.explicitViewportWidth = 0;
        session.explicitViewportHeight = 0;
        if (session.width > 0 && session.height > 0) {
          if (
            this.syncSurfaceToVideoDimensions(session, session.width, session.height) &&
            session.useMpv &&
            session.mpvOpened
          ) {
            this.touchSessionPoll(session, 1000);
          }
        }
      }
    });
  }

  private initDisplayDimensions(): void {
    if (this.displayChangeCallback === null) {
      this.refreshCachedDisplayDimensions();
      const cb: (displayId: number) => void = (_displayId: number): void => {
        if (this.detached) return;
        const displayChanged: boolean = this.refreshCachedDisplayDimensions();
        const windowChanged: boolean = this.refreshCachedWindowDimensions(this.mainWindow);
        if (!displayChanged && !windowChanged) return;
        this.resyncAllSessionSurfaces();
      };
      this.displayChangeCallback = cb;
      try {
        display.on('change', cb);
      } catch (_) {
        this.displayChangeCallback = null;
      }
    } else if (this.cachedDisplayWidth <= 0 || this.cachedDisplayHeight <= 0) {
      this.refreshCachedDisplayDimensions();
    }

    if (this.foldDisplayModeCallback === null) {
      const foldCb: (mode: display.FoldDisplayMode) => void = (_mode: display.FoldDisplayMode): void => {
        if (this.detached) return;
        const displayChanged: boolean = this.refreshCachedDisplayDimensions();
        const windowChanged: boolean = this.refreshCachedWindowDimensions(this.mainWindow);
        if (displayChanged || windowChanged) {
          this.resyncAllSessionSurfaces();
        }
      };
      this.foldDisplayModeCallback = foldCb;
      try {
        display.on('foldDisplayModeChange', foldCb);
      } catch (_) {
        this.foldDisplayModeCallback = null;
      }
    }
  }

  private cleanupDisplayListener(): void {
    const cb: ((displayId: number) => void) | null = this.displayChangeCallback;
    this.displayChangeCallback = null;
    if (cb !== null) {
      try {
        display.off('change', cb);
      } catch (_) {}
    }
    const foldCb: ((mode: display.FoldDisplayMode) => void) | null = this.foldDisplayModeCallback;
    this.foldDisplayModeCallback = null;
    if (foldCb !== null) {
      try {
        display.off('foldDisplayModeChange', foldCb);
      } catch (_) {}
    }
  }

  private async initMpvForSession(session: OhosPlayerSession): Promise<void> {
    if (!this.isMpvModuleReady() || session.released) {
      session.useMpv = false;
      return;
    }
    this.ensureMpvNotifyRegistered();
    try {
      const caFile: string = await this.ensureCaFile();
      const shaderCacheDir: string = this.cachedShaderCacheDir.length > 0
        ? this.cachedShaderCacheDir
        : await this.ensureShaderCacheDir().catch((): string => '');
      if (session.released) return;
      const emulatorCompat: boolean = this.isEmulatorOrUnverifiedDevice();
      // Forward session.diagnostics (defaults to false in create(), avoiding 16
      // per-frame mpv diagnostic observers unless explicitly enabled).
      const handle: number = await bilimpv.create(
        session.surfaceId,
        caFile,
        session.diagnostics,
        emulatorCompat,
        shaderCacheDir.length > 0 ? shaderCacheDir : undefined,
      );
      if (session.released) {
        try {
          await bilimpv.release(handle);
        } catch (_) {}
        return;
      }
      session.mpvHandle = handle;
      this.mpvHandleToSession.set(handle, session);
      session.useMpv = true;
      session.mpvOpened = false;
      session.mpvFailedOutput = false;
      session.mpvSentAudioOnly = false;
      session.mpvAudioOnlyActive = false;
      session.mpvNativeEof = false;
      session.mpvSentLavfiComplex = '';
      session.mpvSentAudioFilter = '';
      session.mpvSentHwdecOption = '';
      session.mpvSentRate = 1.0;
      session.mpvSentVolume = 1.0;
      session.hwdec = 'libmpv';
      try {
        bilimpv.resize(handle, session.surfaceWidth, session.surfaceHeight);
      } catch (_) {}
      hilog.info(
        LOG_DOMAIN,
        LOG_TAG,
        'bilimpv.created session=%{public}d handle=%{public}d emulatorCompat=%{public}s',
        session.sessionId,
        handle,
        String(emulatorCompat),
      );
    } catch (err) {
      hilog.warn(
        LOG_DOMAIN,
        LOG_TAG,
        'bilimpv.create failed, falling back to AVPlayer: %{public}s',
        String(err),
      );
      session.useMpv = false;
      session.mpvHandle = 0;
    }
  }

  private applySurfaceSize(session: OhosPlayerSession, width: number, height: number): boolean {
    const w: number = Math.max(1, Math.min(16384, Math.round(width)));
    const h: number = Math.max(1, Math.min(16384, Math.round(height)));
    if (w === session.surfaceWidth && h === session.surfaceHeight) return false;
    session.surfaceWidth = w;
    session.surfaceHeight = h;
    try {
      this.textureRegistry?.setTextureBufferSize(session.textureId, w, h);
    } catch (_) {}
    if (session.useMpv && session.mpvHandle > 0) {
      try {
        bilimpv.resize(session.mpvHandle, w, h);
      } catch (_) {}
    }
    return true;
  }

  private syncSurfaceToVideoDimensions(session: OhosPlayerSession, videoW: number, videoH: number): boolean {
    if (videoW <= 0 || videoH <= 0) return false;
    if (session.explicitViewportWidth > 0 && session.explicitViewportHeight > 0) return false;
    let targetW: number = Math.round(videoW);
    let targetH: number = Math.round(videoH);
    this.initDisplayDimensions();
    if (this.mainWindow !== null && (this.cachedWindowWidth <= 0 || this.cachedWindowHeight <= 0)) {
      this.refreshCachedWindowDimensions(this.mainWindow);
    }
    let capW: number = this.cachedDisplayLandscape ? 1920 : 1080;
    let capH: number = this.cachedDisplayLandscape ? 1080 : 1920;
    if (this.cachedWindowWidth > 0 && this.cachedWindowHeight > 0) {
      capW = Math.max(2, Math.min(2560, this.cachedWindowWidth));
      capH = Math.max(2, Math.min(2560, this.cachedWindowHeight));
    } else if (this.cachedDisplayWidth > 0 && this.cachedDisplayHeight > 0) {
      capW = Math.max(2, Math.min(2560, this.cachedDisplayWidth));
      capH = Math.max(2, Math.min(2560, this.cachedDisplayHeight));
    }
    if (session.rotation === 90 || session.rotation === 270) {
      const tmpCap: number = capW;
      capW = capH;
      capH = tmpCap;
    }
    if (targetW > capW || targetH > capH) {
      const scale: number = Math.min(capW / targetW, capH / targetH);
      targetW = Math.max(2, Math.round(targetW * scale));
      targetH = Math.max(2, Math.round(targetH * scale));
    }
    return this.applySurfaceSize(session, targetW, targetH);
  }

  private async openMedia(
    session: OhosPlayerSession,
    req: OpenRequest,
  ): Promise<void> {
    const epoch: number = ++session.openEpoch;
    session.sourceVersion = req.sourceVersion;
    session.pendingSeekRequestId = 0;
    session.pendingSeekTargetMs = 0;
    session.pendingSeekAtMs = 0;
    session.pendingSeekPrecise = false;
    session.avPendingSeek = false;
    session.stopped = false;
    session.videoCandidates = req.videoCandidates;
    session.audioCandidates = req.audioCandidates;
    session.videoCandidateIndex = 0;
    session.audioCandidateIndex = 0;
    session.explicitViewportWidth = 0;
    session.explicitViewportHeight = 0;
    session.headers = req.headers;
    session.proxy = req.proxy;
    session.autoPlay = req.autoPlay;
    session.paused = !req.autoPlay;
    session.pendingPauseTarget = null;
    session.pendingPauseAtMs = 0;
    session.pausedByAudioSessionDeactivated = false;
    session.pendingStartMs = req.startSeconds > 0.1 ? Math.round(req.startSeconds * 1000) : 0;
    session.lastCacheProfile = req.cacheProfile;
    session.lastExactStart = req.exactStart;
    session.lastHintWidth = req.hintWidth;
    session.lastHintHeight = req.hintHeight;
    if (req.hasAudioOnly) {
      session.audioOnly = req.audioOnly;
    }
    if (req.hasLavfiComplex) {
      session.lavfiComplex = req.lavfiComplex;
    }
    if (req.hasVideoRotation) {
      session.rotation = req.videoRotation;
    }

    if (session.mpvInitPromise !== null) {
      try {
        await session.mpvInitPromise;
      } catch (_) {}
    }
    if (session.released || session.openEpoch !== epoch || session.sourceVersion !== req.sourceVersion) return;

    if (req.videoCandidates.length === 0) {
      session.stopped = true;
      if (session.useMpv) {
        if (session.mpvHandle > 0) {
          try {
            bilimpv.stop(session.mpvHandle);
          } catch (_) {}
        }
      } else {
        await this.disposePlayers(session);
      }
      this.emitDiscrete(session, 'error', -1, '播放地址为空');
      return;
    }

    if (session.useMpv) {
      const ok: boolean = await this.openMediaMpv(session, req);
      if (ok || session.released || session.sourceVersion !== req.sourceVersion) {
        return;
      }
      // Fall back to AVPlayer if native libbilimpv failed to initialize/open.
      await this.fallbackSessionToAvPlayer(session, 'bilimpv open failed');
      return;
    }

    if (req.hintWidth > 0 && req.hintHeight > 0) {
      this.syncSurfaceToVideoDimensions(session, req.hintWidth, req.hintHeight);
    }
    await this.prepareCurrentCandidate(session, req.sourceVersion);
  }

  private async openMediaMpv(
    session: OhosPlayerSession,
    req: OpenRequest,
  ): Promise<boolean> {
    // Serialize open/reload operations per session so concurrent opens cannot
    // race bilimpv.open or leak native handles.
    while (session.mpvOpenPromise !== null) {
      try {
        await session.mpvOpenPromise;
      } catch (_) {}
      if (session.released || session.sourceVersion !== req.sourceVersion) return true;
    }
    let ok: boolean = true;
    const runPromise: Promise<void> = (async (): Promise<void> => {
      ok = await this.openMediaMpvSerialized(session, req);
    })();
    session.mpvOpenPromise = runPromise;
    try {
      await runPromise;
    } finally {
      if (session.mpvOpenPromise === runPromise) {
        session.mpvOpenPromise = null;
      }
    }
    return ok;
  }

  private async openMediaMpvSerialized(
    session: OhosPlayerSession,
    req: OpenRequest,
  ): Promise<boolean> {
    if (session.released || session.sourceVersion !== req.sourceVersion) return true;

    const primaryVideo: string = this.normalizeMpvUrl(req.videoCandidates[0] ?? '');
    const primaryAudio: string = req.audioCandidates.length > 0
      ? this.normalizeMpvUrl(req.audioCandidates[0])
      : '';
    if (primaryVideo.length === 0) {
      this.emitDiscrete(session, 'error', -1, '播放地址为空');
      return true;
    }

    const normalizedHeaders: Record<string, string> = this.normalizeHeaders(primaryVideo, req.headers);
    const headerLines: Array<string> = this.formatMpvHeaders(normalizedHeaders);
    const safeProxy: string = this.sanitizeProxy(req.proxy);
    const safeStart: number = Number.isFinite(req.startSeconds) && req.startSeconds > 0.1 ? req.startSeconds : 0;

    const adopted: boolean = await this.tryAdoptPreloader(
      session,
      req,
      primaryVideo,
      primaryAudio,
      headerLines,
      safeProxy,
      safeStart,
    );
    if (session.released || session.sourceVersion !== req.sourceVersion) return true;
    if (adopted) {
      return true;
    }

    if (session.mpvHandle === 0 || session.mpvFailedOutput) {
      await this.releaseMpvHandle(session);
      if (session.released || session.sourceVersion !== req.sourceVersion) return true;
      const initPromise: Promise<void> = this.initMpvForSession(session);
      session.mpvInitPromise = initPromise;
      try {
        await initPromise;
      } finally {
        if (session.mpvInitPromise === initPromise) {
          session.mpvInitPromise = null;
        }
      }
      if (!session.useMpv || session.mpvHandle === 0) {
        return false;
      }
    }
    if (session.released || session.sourceVersion !== req.sourceVersion) return true;

    const videoBackups: Array<string> = [];
    for (let i: number = 1; i < req.videoCandidates.length && videoBackups.length < 8; i++) {
      const u: string = this.normalizeMpvUrl(req.videoCandidates[i]);
      if (u.length > 0) videoBackups.push(u);
    }
    const audioBackups: Array<string> = [];
    for (let i: number = 1; i < req.audioCandidates.length && audioBackups.length < 8; i++) {
      const u: string = this.normalizeMpvUrl(req.audioCandidates[i]);
      if (u.length > 0) audioBackups.push(u);
    }

    const shaderCacheDir: string = this.cachedShaderCacheDir.length > 0
      ? this.cachedShaderCacheDir
      : await this.ensureShaderCacheDir().catch((): string => '');
    if (session.released || session.sourceVersion !== req.sourceVersion) return true;

    session.loaded = false;
    session.eof = false;
    session.mpvNativeEof = false;
    session.mpvAudioOnlyActive = false;
    session.buffering = true;
    session.width = 0;
    session.height = 0;
    session.durationMs = 0;
    session.hasEmittedState = false;
    session.firstFrameEmitted = false;
    session.hadPreviousMedia = session.mpvOpened;
    session.mpvPlaybackRestartSeen = false;
    session.mpvPlaybackRestartAtMs = 0;
    session.awaitingResizeForFirstFrame = false;
    session.resizeRequestedAtMs = 0;
    session.resizeAckedAtMs = 0;
    session.mpvAutoPlayDispatched = false;
    session.mpvPlayObserved = false;
    session.mpvLoadFailed = false;
    session.positionMs = session.pendingStartMs;
    session.bufferedMs = 0;

    // Pre-size surface BEFORE bilimpv.open()/reload() using hinted video dimensions
    // so mid-startup EGL resize and first-frame blackout are avoided.
    if (req.hintWidth > 0 && req.hintHeight > 0) {
      this.syncSurfaceToVideoDimensions(session, req.hintWidth, req.hintHeight);
    }

    const handle: number = session.mpvHandle;
    try {
      // Skip redundant C++ audioOnly/setProperty calls when unchanged from current handle state.
      const targetAudioOnly: boolean = req.hasAudioOnly ? req.audioOnly : session.audioOnly;
      if (targetAudioOnly !== session.mpvSentAudioOnly) {
        try {
          bilimpv.audioOnly(handle, targetAudioOnly);
          session.mpvSentAudioOnly = targetAudioOnly;
        } catch (_) {}
      }
      if (typeof bilimpv.setProperty === 'function') {
        const targetLavfi: string = req.hasLavfiComplex ? req.lavfiComplex : session.lavfiComplex;
        if (targetLavfi !== session.mpvSentLavfiComplex) {
          try {
            bilimpv.setProperty(handle, 'lavfi-complex', targetLavfi);
            session.mpvSentLavfiComplex = targetLavfi;
          } catch (_) {}
        }
        if (session.audioFilter !== session.mpvSentAudioFilter) {
          try {
            bilimpv.setProperty(handle, 'af', session.audioFilter);
            session.mpvSentAudioFilter = session.audioFilter;
          } catch (_) {}
        }
        if (session.hwdecOption.length > 0 && session.hwdecOption !== session.mpvSentHwdecOption) {
          try {
            bilimpv.setProperty(handle, 'hwdec', session.hwdecOption);
            session.mpvSentHwdecOption = session.hwdecOption;
          } catch (_) {}
        }
      }
      const shaderArg: string | undefined = shaderCacheDir.length > 0 ? shaderCacheDir : undefined;
      const effectiveAutoPlay: boolean = session.autoPlay && !session.paused;
      const effectiveStart: number = session.pendingSeekAtMs > 0
        ? Math.max(0, session.pendingStartMs / 1000)
        : safeStart;
      if (session.pendingSeekAtMs > 0 && session.pendingSeekRequestId === 0) {
        session.pendingSeekAtMs = 0;
      }
      if (!session.mpvOpened) {
        await bilimpv.open(
          handle,
          primaryVideo,
          primaryAudio,
          headerLines,
          safeProxy,
          videoBackups,
          audioBackups,
          effectiveStart > 0 ? effectiveStart : 0,
          effectiveAutoPlay,
          req.cacheProfile,
          req.exactStart,
          shaderArg,
        );
        // OpenNative succeeded in C++: mark opened unconditionally before any
        // sourceVersion bailout so superseding calls use bilimpv.reload.
        session.mpvOpened = true;
        if (session.released || session.sourceVersion !== req.sourceVersion) {
          if (!session.released && session.stopped && session.mpvHandle === handle) {
            try {
              bilimpv.stop(handle);
            } catch (_) {}
          }
          return true;
        }
        session.mpvExpectedSourceVersion = 0;
      } else {
        const reloadVersion: number = ++session.mpvReloadSeq;
        bilimpv.reload(
          handle,
          primaryVideo,
          primaryAudio,
          headerLines,
          effectiveStart,
          reloadVersion,
          videoBackups,
          audioBackups,
          safeProxy,
          effectiveAutoPlay,
          req.cacheProfile,
          req.exactStart,
          shaderArg,
        );
        session.mpvExpectedSourceVersion = reloadVersion;
      }

      if (session.rate !== session.mpvSentRate) {
        try {
          bilimpv.rate(handle, session.rate);
          session.mpvSentRate = session.rate;
        } catch (_) {}
      }
      if (session.volume !== session.mpvSentVolume) {
        try {
          bilimpv.volume(handle, session.volume);
          session.mpvSentVolume = session.volume;
        } catch (_) {}
      }
      this.touchSessionPoll(session, 5000);
      this.startStartupPoll(session);
      this.emitState(session);
      return true;
    } catch (err) {
      hilog.error(
        LOG_DOMAIN,
        LOG_TAG,
        'bilimpv.open/reload failed session=%{public}d err=%{public}s',
        session.sessionId,
        String(err),
      );
      if (!session.mpvOpened) {
        return false;
      }
      this.emitDiscrete(session, 'error', -2, String(err));
      return true;
    }
  }

  private normalizeHwdecOption(raw: string): string {
    return raw.trim().toLowerCase() === 'no' ? 'no' : 'auto-safe';
  }

  private buildHeadersKey(headerLines: Array<string>): string {
    if (headerLines.length === 0) return '';
    const sorted: Array<string> = headerLines.slice().sort();
    return sorted.join('\n');
  }

  private handlePreloadMedia(call: MethodCall, result: MethodResult): void {
    if (
      this.detached ||
      !this.isMpvModuleReady() ||
      typeof bilimpv.createPreloader !== 'function' ||
      typeof bilimpv.adopt !== 'function'
    ) {
      result.success(false);
      return;
    }
    this.ensureMpvNotifyRegistered();
    const videoUrl: string = this.readString(call.argument('videoUrl'));
    const audioUrl: string = this.readString(call.argument('audioUrl'));
    const videoBackupsRaw: Array<string> = this.readStringList(call.argument('videoBackups'));
    const audioBackupsRaw: Array<string> = this.readStringList(call.argument('audioBackups'));
    const headers: Record<string, string> = this.readHeaders(call.argument('headers'));
    const proxy: string = this.readString(call.argument('proxy'));
    const startSec: number = this.readNumber(call.argument('startSeconds'), 0);
    const rawCacheProfile: string = this.readString(call.argument('cacheProfile')).trim().toLowerCase();
    let cacheProfile: string = rawCacheProfile;
    if (cacheProfile !== 'vod' && cacheProfile !== 'live' && cacheProfile !== 'local') {
      cacheProfile = (videoUrl.startsWith('file://') || videoUrl.startsWith('/')) ? 'local' : 'vod';
    }
    const exactStart: boolean = this.readBool(call.argument('exactStart'), false);
    const hwdecOption: string = this.normalizeHwdecOption(this.readString(call.argument('hwdec')));

    const videoCandidates: Array<string> = this.mergeCandidates(videoUrl, videoBackupsRaw);
    const audioCandidates: Array<string> = this.mergeCandidates(audioUrl, audioBackupsRaw);
    const primaryVideo: string = this.normalizeMpvUrl(videoCandidates[0] ?? '');
    const primaryAudio: string = audioCandidates.length > 0
      ? this.normalizeMpvUrl(audioCandidates[0])
      : '';
    if (primaryVideo.length === 0) {
      result.success(false);
      return;
    }

    const videoBackups: Array<string> = [];
    for (let i: number = 1; i < videoCandidates.length && videoBackups.length < 8; i++) {
      const u: string = this.normalizeMpvUrl(videoCandidates[i]);
      if (u.length > 0) videoBackups.push(u);
    }
    const audioBackups: Array<string> = [];
    for (let i: number = 1; i < audioCandidates.length && audioBackups.length < 8; i++) {
      const u: string = this.normalizeMpvUrl(audioCandidates[i]);
      if (u.length > 0) audioBackups.push(u);
    }

    const normalizedHeaders: Record<string, string> = this.normalizeHeaders(primaryVideo, headers);
    const headerLines: Array<string> = this.formatMpvHeaders(normalizedHeaders);
    const headersKey: string = this.buildHeadersKey(headerLines);
    const safeProxy: string = this.sanitizeProxy(proxy);
    const safeStart: number = Number.isFinite(startSec) && startSec > 0.1 ? startSec : 0;

    const nowMs: number = Date.now();
    const existing: OhosPreloaderEntry | null = this.preloader;
    const isLocal: boolean = cacheProfile === 'local';
    if (
      existing !== null &&
      !existing.failed &&
      nowMs - existing.createdAtMs <= PRELOAD_TTL_MS &&
      existing.videoUrl === primaryVideo &&
      existing.audioUrl === primaryAudio &&
      (isLocal || existing.headersKey === headersKey) &&
      (isLocal || existing.proxy === safeProxy) &&
      existing.cacheProfile === cacheProfile &&
      this.normalizeHwdecOption(existing.hwdecOption) === hwdecOption &&
      Math.abs(existing.startSeconds - safeStart) < 0.5 &&
      (safeStart === 0 || existing.exactStart === exactStart)
    ) {
      result.success(true);
      return;
    }

    this.clearPreloader();
    const seq: number = ++this.preloadSeq;
    this.pendingPreloadUrl = primaryVideo;
    this.startPreloadAsync(
      seq,
      primaryVideo,
      primaryAudio,
      videoBackups,
      audioBackups,
      headerLines,
      headersKey,
      safeProxy,
      safeStart,
      cacheProfile,
      exactStart,
      hwdecOption,
    ).then((started: boolean): void => {
      this.replySuccess(result, started);
    }).catch((): void => {
      this.replySuccess(result, false);
    });
  }

  private async startPreloadAsync(
    seq: number,
    primaryVideo: string,
    primaryAudio: string,
    videoBackups: Array<string>,
    audioBackups: Array<string>,
    headerLines: Array<string>,
    headersKey: string,
    safeProxy: string,
    safeStart: number,
    cacheProfile: string,
    exactStart: boolean,
    hwdecOption: string,
  ): Promise<boolean> {
    try {
      const caFile: string = await this.ensureCaFile();
      const shaderCacheDir: string = this.cachedShaderCacheDir.length > 0
        ? this.cachedShaderCacheDir
        : await this.ensureShaderCacheDir().catch((): string => '');
      if (seq !== this.preloadSeq || this.detached) {
        return false;
      }
      const emulatorCompat: boolean = this.isEmulatorOrUnverifiedDevice();
      const handle: number = await bilimpv.createPreloader(
        caFile,
        emulatorCompat,
        shaderCacheDir.length > 0 ? shaderCacheDir : undefined,
      );
      if (seq !== this.preloadSeq || this.detached) {
        bilimpv.release(handle).catch((): void => {});
        return false;
      }
      if (hwdecOption.length > 0 && typeof bilimpv.setProperty === 'function') {
        try {
          bilimpv.setProperty(handle, 'hwdec', hwdecOption);
        } catch (_) {}
      }
      const entry: OhosPreloaderEntry = new OhosPreloaderEntry(
        seq,
        handle,
        primaryVideo,
        primaryAudio,
        headersKey,
        safeProxy,
        safeStart,
        exactStart,
        cacheProfile,
        hwdecOption,
        Date.now(),
      );
      this.preloader = entry;
      this.pendingPreloadUrl = '';
      entry.ttlTimerId = setTimeout((): void => {
        if (this.preloader === entry) {
          hilog.info(LOG_DOMAIN, LOG_TAG, 'Preloader TTL expired handle=%{public}d', entry.handle);
          this.clearPreloader();
        }
      }, PRELOAD_TTL_MS);

      const shaderArg: string | undefined = shaderCacheDir.length > 0 ? shaderCacheDir : undefined;
      const openPromise: Promise<void> = (async (): Promise<void> => {
        try {
          await bilimpv.open(
            handle,
            primaryVideo,
            primaryAudio,
            headerLines,
            safeProxy,
            videoBackups,
            audioBackups,
            safeStart > 0 ? safeStart : 0,
            false,
            cacheProfile,
            exactStart,
            shaderArg,
          );
          entry.opened = true;
        } catch (err) {
          entry.failed = true;
          hilog.warn(
            LOG_DOMAIN,
            LOG_TAG,
            'Preloader open failed handle=%{public}d err=%{public}s',
            handle,
            String(err),
          );
          if (this.preloader === entry) {
            this.clearPreloader();
          }
        } finally {
          entry.openPromise = null;
        }
      })();
      entry.openPromise = openPromise;
      hilog.info(
        LOG_DOMAIN,
        LOG_TAG,
        'Preloader started handle=%{public}d profile=%{public}s',
        handle,
        cacheProfile,
      );
      return true;
    } catch (err) {
      if (seq === this.preloadSeq) {
        this.pendingPreloadUrl = '';
      }
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'Preloader create failed: %{public}s', String(err));
      return false;
    }
  }

  private clearPreloader(): void {
    this.preloadSeq++;
    this.pendingPreloadUrl = '';
    const entry: OhosPreloaderEntry | null = this.preloader;
    this.preloader = null;
    if (entry === null) return;
    if (entry.ttlTimerId >= 0) {
      clearTimeout(entry.ttlTimerId);
      entry.ttlTimerId = -1;
    }
    const handle: number = entry.handle;
    if (handle > 0) {
      bilimpv.release(handle).catch((): void => {});
    }
  }

  private async tryAdoptPreloader(
    session: OhosPlayerSession,
    req: OpenRequest,
    primaryVideo: string,
    primaryAudio: string,
    headerLines: Array<string>,
    safeProxy: string,
    safeStart: number,
  ): Promise<boolean> {
    if (typeof bilimpv.adopt !== 'function') return false;
    const entry: OhosPreloaderEntry | null = this.preloader;
    if (entry === null) {
      if (this.pendingPreloadUrl.length > 0) {
        this.clearPreloader();
      }
      return false;
    }
    if (entry.failed) {
      this.clearPreloader();
      return false;
    }
    const nowMs: number = Date.now();
    if (nowMs - entry.createdAtMs > PRELOAD_TTL_MS) {
      this.clearPreloader();
      return false;
    }
    const headersKey: string = this.buildHeadersKey(headerLines);
    const sessionHwdec: string = this.normalizeHwdecOption(session.hwdecOption);
    const isLocal: boolean = req.cacheProfile === 'local';
    if (
      entry.videoUrl !== primaryVideo ||
      entry.audioUrl !== primaryAudio ||
      (!isLocal && entry.proxy !== safeProxy) ||
      this.normalizeHwdecOption(entry.hwdecOption) !== sessionHwdec ||
      entry.cacheProfile !== req.cacheProfile ||
      Math.abs(entry.startSeconds - safeStart) >= 0.5 ||
      (safeStart !== 0 && entry.exactStart !== req.exactStart) ||
      (!isLocal && entry.headersKey !== headersKey)
    ) {
      this.clearPreloader();
      return false;
    }

    if (!entry.opened && entry.openPromise !== null) {
      try {
        await entry.openPromise;
      } catch (_) {}
    }
    if (session.released || session.stopped || session.sourceVersion !== req.sourceVersion) {
      return false;
    }
    if (this.preloader !== entry) {
      return false;
    }
    if (!entry.opened || entry.failed) {
      this.clearPreloader();
      return false;
    }
    if (Date.now() - entry.createdAtMs > PRELOAD_TTL_MS) {
      this.clearPreloader();
      return false;
    }

    let preState: MpvState;
    try {
      preState = bilimpv.poll(entry.handle);
    } catch (err) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'Preloader poll failed before adopt: %{public}s', String(err));
      this.clearPreloader();
      return false;
    }
    const preEvents: Array<MpvEvent> = preState.events ?? [];
    for (let i: number = 0; i < preEvents.length; i++) {
      const kind: string = preEvents[i].kind;
      if (kind === 'error' || kind === 'audio-error' || kind === 'end-file') {
        hilog.warn(
          LOG_DOMAIN,
          LOG_TAG,
          'Preloader discarded due to event=%{public}s code=%{public}d',
          kind,
          preEvents[i].errorCode,
        );
        this.clearPreloader();
        return false;
      }
    }
    if (preState.eof) {
      this.clearPreloader();
      return false;
    }

    this.preloader = null;
    if (entry.ttlTimerId >= 0) {
      clearTimeout(entry.ttlTimerId);
      entry.ttlTimerId = -1;
    }
    const handle: number = entry.handle;

    // Release previous handle first so the Flutter EGL Surface is exclusively owned.
    await this.releaseMpvHandle(session);
    if (session.released || session.stopped || session.sourceVersion !== req.sourceVersion) {
      await bilimpv.release(handle).catch((): void => {});
      return false;
    }

    session.loaded = false;
    session.eof = false;
    session.mpvNativeEof = false;
    session.mpvAudioOnlyActive = false;
    session.buffering = true;
    session.width = 0;
    session.height = 0;
    session.durationMs = 0;
    session.hasEmittedState = false;
    session.firstFrameEmitted = false;
    session.hadPreviousMedia = false;
    session.mpvPlaybackRestartSeen = false;
    session.mpvPlaybackRestartAtMs = 0;
    session.awaitingResizeForFirstFrame = false;
    session.resizeRequestedAtMs = 0;
    session.resizeAckedAtMs = 0;
    session.mpvAutoPlayDispatched = false;
    session.mpvPlayObserved = false;
    session.mpvLoadFailed = false;
    session.positionMs = session.pendingStartMs;
    session.bufferedMs = 0;

    const hintW: number = req.hintWidth > 0 ? req.hintWidth : preState.width;
    const hintH: number = req.hintHeight > 0 ? req.hintHeight : preState.height;
    if (hintW > 0 && hintH > 0) {
      this.syncSurfaceToVideoDimensions(session, hintW, hintH);
    }

    const targetAudioOnly: boolean = req.hasAudioOnly ? req.audioOnly : session.audioOnly;
    const targetLavfi: string = req.hasLavfiComplex ? req.lavfiComplex : session.lavfiComplex;
    try {
      try {
        bilimpv.resize(handle, session.surfaceWidth, session.surfaceHeight);
      } catch (_) {}
      if (targetAudioOnly) {
        try {
          bilimpv.audioOnly(handle, true);
        } catch (_) {}
      }
      if (typeof bilimpv.setProperty === 'function') {
        if (targetLavfi.length > 0) {
          try {
            bilimpv.setProperty(handle, 'lavfi-complex', targetLavfi);
          } catch (_) {}
        }
        if (session.audioFilter.length > 0) {
          try {
            bilimpv.setProperty(handle, 'af', session.audioFilter);
          } catch (_) {}
        }
      }
      if (session.rate !== 1.0) {
        try {
          bilimpv.rate(handle, session.rate);
        } catch (_) {}
      }
      if (session.volume !== 1.0) {
        try {
          bilimpv.volume(handle, session.volume);
        } catch (_) {}
      }

      const effectiveAutoPlay: boolean = session.autoPlay && !session.paused;
      session.useMpv = true;
      session.mpvHandle = handle;
      session.mpvOpened = true;
      session.mpvExpectedSourceVersion = 0;
      session.mpvReloadSeq = 0;
      session.mpvFailedOutput = false;
      session.mpvSentAudioOnly = targetAudioOnly;
      session.mpvSentLavfiComplex = targetLavfi;
      session.mpvSentAudioFilter = session.audioFilter;
      session.mpvSentHwdecOption = entry.hwdecOption;
      session.mpvSentRate = session.rate;
      session.mpvSentVolume = session.volume;
      session.hwdec = 'libmpv';
      this.mpvHandleToSession.set(handle, session);

      await bilimpv.adopt(handle, session.surfaceId, effectiveAutoPlay);
      if (session.released || session.stopped || session.sourceVersion !== req.sourceVersion) {
        if (this.mpvHandleToSession.get(handle) === session) {
          this.mpvHandleToSession.delete(handle);
        }
        if (session.mpvHandle === handle) {
          session.mpvHandle = 0;
          session.mpvOpened = false;
        }
        try {
          bilimpv.stop(handle);
        } catch (_) {}
        await bilimpv.release(handle).catch((): void => {});
        return false;
      }

      hilog.info(
        LOG_DOMAIN,
        LOG_TAG,
        'Adopted preloader handle=%{public}d into session=%{public}d autoPlay=%{public}s',
        handle,
        session.sessionId,
        String(effectiveAutoPlay),
      );

      this.touchSessionPoll(session, 5000);
      this.startStartupPoll(session);
      this.pollMpvSession(session);
      this.ensureTicker();
      this.emitState(session);
      return true;
    } catch (err) {
      if (this.mpvHandleToSession.get(handle) === session) {
        this.mpvHandleToSession.delete(handle);
      }
      if (session.mpvHandle === handle) {
        session.mpvHandle = 0;
        session.mpvOpened = false;
      }
      hilog.warn(
        LOG_DOMAIN,
        LOG_TAG,
        'bilimpv.adopt failed handle=%{public}d err=%{public}s; falling back to normal open',
        handle,
        String(err),
      );
      await bilimpv.release(handle).catch((): void => {});
      return false;
    }
  }

  private onMpvNotify(handle: number): void {
    if (this.detached || handle <= 0) return;
    const session: OhosPlayerSession | undefined = this.mpvHandleToSession.get(handle);
    if (
      session === undefined ||
      session.released ||
      !session.useMpv ||
      session.mpvHandle !== handle ||
      session.mpvFailedOutput
    ) {
      return;
    }
    this.pollMpvSession(session);
    this.ensureTicker();
  }

  private async fallbackSessionToAvPlayer(session: OhosPlayerSession, reason: string): Promise<void> {
    if (session.released || session.mpvFallbackTriggered) return;
    session.mpvFallbackTriggered = true;
    this.stopStartupPoll(session);
    hilog.warn(
      LOG_DOMAIN,
      LOG_TAG,
      'Switching session=%{public}d from libbilimpv to AVPlayer fallback: %{public}s',
      session.sessionId,
      reason,
    );
    const version: number = session.sourceVersion;
    session.useMpv = false;
    session.mpvNativeEof = false;
    session.mpvAudioOnlyActive = false;
    session.paused = !session.autoPlay;
    session.pendingPauseTarget = null;
    session.pendingPauseAtMs = 0;
    await this.releaseMpvHandle(session);
    if (session.released || session.sourceVersion !== version) return;
    try {
      await this.prepareCurrentCandidate(session, version);
    } catch (err) {
      if (!session.released && session.sourceVersion === version) {
        this.emitTerminalAvVideoError(session, -4, String(err));
      }
    }
  }

  private pollMpvSession(session: OhosPlayerSession): void {
    const handle: number = session.mpvHandle;
    if (handle <= 0 || session.released || session.mpvFailedOutput) return;
    if (session.stopped) {
      try {
        bilimpv.poll(handle);
      } catch (_) {}
      return;
    }
    let state: MpvState;
    try {
      state = bilimpv.poll(handle);
    } catch (err) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'bilimpv.poll failed: %{public}s', String(err));
      session.mpvFailedOutput = true;
      session.mpvOpened = false;
      this.stopStartupPoll(session);
      if (!session.firstFrameEmitted && !session.mpvFallbackTriggered) {
        this.fallbackSessionToAvPlayer(session, 'poll exception').catch((): void => {});
      } else {
        this.releaseMpvHandle(session).catch((): void => {});
        this.emitDiscrete(session, 'error', MPV_ERROR_UNINITIALIZED, '播放内核发生错误');
      }
      return;
    }

    if (session.mpvExpectedSourceVersion > 0 && state.sourceVersion !== session.mpvExpectedSourceVersion) {
      return;
    }

    const nowMs: number = Date.now();
    const seekInFlight: boolean =
      session.pendingSeekRequestId > 0 &&
      (!session.loaded || nowMs - session.pendingSeekAtMs < 2500);
    if (session.loaded && session.pendingSeekRequestId > 0 && !seekInFlight) {
      session.pendingSeekRequestId = 0;
      session.pendingSeekAtMs = 0;
    }

    const hasAudioClock: boolean = Number.isFinite(state.audioPts) && state.audioPts >= 0;
    const rawPosSec: number = hasAudioClock
      ? state.audioPts
      : (Number.isFinite(state.position) && state.position >= 0 ? state.position : 0);
    if (!seekInFlight && (session.firstFrameEmitted || session.pendingStartMs <= 0 || rawPosSec > 0)) {
      session.positionMs = Math.max(0, Math.round(rawPosSec * 1000));
    }

    if (Number.isFinite(state.duration) && state.duration > 0) {
      session.durationMs = Math.round(state.duration * 1000);
    }
    const cacheDurMs: number = Number.isFinite(state.cacheDuration) && state.cacheDuration > 0
      ? Math.round(state.cacheDuration * 1000)
      : 0;
    const computedBuffered: number = session.positionMs + cacheDurMs;
    session.bufferedMs = session.durationMs > 0
      ? Math.min(session.durationMs, computedBuffered)
      : computedBuffered;
    const cacheSpeedVal: number = state.cacheSpeed ?? 0;
    session.cacheSpeed = Number.isFinite(cacheSpeedVal) && cacheSpeedVal > 0
      ? Math.round(cacheSpeedVal)
      : 0;
    session.buffering = state.buffering;
    session.preloaded = state.preloaded;
    const droppedFramesVal: number = state.droppedFrames ?? 0;
    session.droppedFrames = Number.isFinite(droppedFramesVal) && droppedFramesVal > 0
      ? Math.round(droppedFramesVal)
      : 0;
    const estFpsVal: number = state.estimatedVideoFps ?? 0;
    const fps: number = Number.isFinite(state.videoFps) && state.videoFps > 0
      ? state.videoFps
      : (Number.isFinite(estFpsVal) && estFpsVal > 0 ? estFpsVal : 0);
    session.videoFps = fps;
    if (Number.isFinite(state.speed) && state.speed > 0) {
      session.rate = state.speed;
    }
    if (state.hwdec && state.hwdec.length > 0 && state.hwdec !== 'no') {
      session.hwdec = state.hwdec;
    } else {
      session.hwdec = 'libmpv_sw';
    }

    if (state.width > 0 && state.height > 0 &&
      (state.width !== session.width || state.height !== session.height)) {
      session.width = state.width;
      session.height = state.height;
      const resized: boolean = this.syncSurfaceToVideoDimensions(session, state.width, state.height);
      if (resized && !session.firstFrameEmitted) {
        session.awaitingResizeForFirstFrame = true;
        session.resizeRequestedAtMs = Date.now();
        session.resizeAckedAtMs = 0;
        this.ensureTicker();
      }
    }

    let mpvEndedWithError: boolean = false;
    const events: Array<MpvEvent> = state.events ?? [];
    for (let i: number = 0; i < events.length; i++) {
      if (session.released || !session.useMpv) return;
      const ev: MpvEvent = events[i];
      if (ev.kind === 'file-loaded') {
        this.onMpvLoaded(session, state.paused);
      } else if (ev.kind === 'resized') {
        if (session.awaitingResizeForFirstFrame && session.resizeAckedAtMs === 0) {
          session.resizeAckedAtMs = Date.now();
        }
      } else if (ev.kind === 'playback-restart') {
        session.buffering = false;
        session.mpvPlaybackRestartSeen = true;
        if (session.mpvPlaybackRestartAtMs === 0) {
          session.mpvPlaybackRestartAtMs = Date.now();
        }
        if (ev.request >= 0) {
          const reqId: number = Math.round(ev.request);
          if (session.pendingSeekRequestId > 0 && reqId < session.pendingSeekRequestId) {
            continue;
          }
          if (reqId >= session.pendingSeekRequestId) {
            session.pendingSeekRequestId = 0;
            session.pendingSeekAtMs = 0;
          }
          const landingPos: number = Number.isFinite(ev.position) && ev.position >= 0
            ? ev.position
            : session.positionMs / 1000;
          session.positionMs = Math.round(landingPos * 1000);
          this.emitDiscrete(session, 'seekDone', 0, '', reqId, landingPos);
        }
      } else if (ev.kind === 'seek-rejected') {
        if (ev.request >= 0) {
          const reqId: number = Math.round(ev.request);
          if (session.pendingSeekRequestId > 0 && reqId < session.pendingSeekRequestId) {
            continue;
          }
          if (reqId >= session.pendingSeekRequestId) {
            session.pendingSeekRequestId = 0;
            session.pendingSeekAtMs = 0;
          }
          const landingPos: number = Number.isFinite(ev.position) && ev.position >= 0
            ? ev.position
            : session.positionMs / 1000;
          session.positionMs = Math.round(landingPos * 1000);
          this.emitDiscrete(session, 'seekDone', 0, '', reqId, landingPos);
        }
      } else if (ev.kind === 'playing') {
        if (session.pendingPauseTarget === false) {
          session.pendingPauseTarget = null;
          session.pendingPauseAtMs = 0;
        }
        if (session.pendingPauseTarget === null) {
          session.paused = false;
        }
        session.mpvPlayObserved = true;
      } else if (ev.kind === 'paused') {
        if (session.pendingPauseTarget === true) {
          session.pendingPauseTarget = null;
          session.pendingPauseAtMs = 0;
        }
        if (session.pendingPauseTarget === null && (!session.autoPlay || session.mpvPlayObserved)) {
          session.paused = true;
        }
      } else if (ev.kind === 'audio-mode') {
        const wasMpvAudioOnly: boolean = session.mpvAudioOnlyActive;
        session.mpvAudioOnlyActive = ev.request === 1;
        session.audioOnly = session.mpvAudioOnlyActive;
        if (
          wasMpvAudioOnly &&
          !session.mpvAudioOnlyActive &&
          session.mpvHandle > 0 &&
          session.surfaceWidth > 0 &&
          session.surfaceHeight > 0
        ) {
          try {
            bilimpv.resize(session.mpvHandle, session.surfaceWidth, session.surfaceHeight);
          } catch (_) {}
        }
      } else if (ev.kind === 'end-file') {
        if (!state.loaded) {
          session.loaded = false;
          session.mpvLoadFailed = true;
          session.pendingSeekRequestId = 0;
          session.pendingSeekAtMs = 0;
          this.stopStartupPoll(session);
        }
        if (ev.errorCode < 0) {
          if (this.handleMpvError(session, ev.errorCode, '播放内核读取媒体结束失败')) {
            return;
          }
          mpvEndedWithError = true;
          session.paused = true;
          session.pendingPauseTarget = null;
          session.pendingPauseAtMs = 0;
          session.buffering = false;
          this.emitState(session);
        } else if (!session.eof) {
          session.eof = true;
          session.paused = true;
          session.pendingPauseTarget = null;
          session.pendingPauseAtMs = 0;
          this.emitDiscrete(session, 'eof');
        }
      } else if (ev.kind === 'audio-error' || ev.kind === 'error') {
        const isAudioError: boolean = ev.kind === 'audio-error';
        if (isAudioError) {
          try {
            bilimpv.pause(handle);
          } catch (_) {}
        }
        if (isAudioError || !session.loaded || !state.loaded) {
          session.mpvLoadFailed = true;
          session.loaded = false;
          session.paused = true;
          session.pendingPauseTarget = null;
          session.pendingPauseAtMs = 0;
          session.buffering = false;
          session.pendingSeekRequestId = 0;
          session.pendingSeekAtMs = 0;
          this.stopStartupPoll(session);
          this.emitState(session);
        }
        const httpStatus: number =
          (ev.request === 403 || ev.request === 410)
            ? ev.request
            : ((ev.errorCode === 403 || ev.errorCode === 410) ? ev.errorCode : 0);
        const baseMsg: string = isAudioError ? '音轨加载失败' : '播放内核无法读取当前线路';
        const msg: string = httpStatus > 0
          ? baseMsg + ' (HTTP ' + String(httpStatus) + ')'
          : baseMsg;
        if (this.handleMpvError(session, ev.errorCode, msg)) {
          return;
        }
      }
    }

    if (session.released || !session.useMpv || mpvEndedWithError) return;

    if (!session.loaded && state.loaded) {
      this.onMpvLoaded(session, state.paused);
    }

    if (state.loaded && !state.paused) {
      session.mpvPlayObserved = true;
      session.mpvAutoPlayDispatched = true;
    }

    const seekStillInFlight: boolean =
      session.pendingSeekRequestId > 0 &&
      (!session.loaded || nowMs - session.pendingSeekAtMs < 2500);
    if (!seekStillInFlight) {
      const nativeEofRising: boolean = state.eof && !session.mpvNativeEof;
      session.mpvNativeEof = state.eof;
      if (session.loaded && !session.eof && nativeEofRising) {
        session.eof = true;
        session.paused = true;
        session.pendingPauseTarget = null;
        session.pendingPauseAtMs = 0;
        this.emitDiscrete(session, 'eof');
      } else if (!state.eof) {
        session.eof = false;
      }
    } else if (!state.eof) {
      session.mpvNativeEof = false;
      session.eof = false;
    }

    if (session.pendingPauseTarget !== null) {
      if (
        state.paused === session.pendingPauseTarget ||
        Date.now() - session.pendingPauseAtMs >= 1500
      ) {
        session.pendingPauseTarget = null;
        session.pendingPauseAtMs = 0;
      }
    }

    if (
      session.pendingPauseTarget === null &&
      session.loaded &&
      !session.eof &&
      (session.mpvPlayObserved || !session.autoPlay)
    ) {
      session.paused = state.paused;
    }

    this.maybeEmitMpvFirstFrame(session, state);
    this.emitState(session);
  }

  private maybeEmitMpvFirstFrame(session: OhosPlayerSession, state: MpvState): void {
    if (session.firstFrameEmitted || !session.mpvPlaybackRestartSeen) return;
    const isAudioOnlyStream: boolean = session.audioOnly || (state.loaded && !state.videoSelected);
    if (!isAudioOnlyStream && (session.width <= 0 || session.height <= 0)) return;
    if (!isAudioOnlyStream && session.awaitingResizeForFirstFrame) {
      const resizeSettled: boolean =
        session.resizeAckedAtMs > 0 ||
        (session.resizeRequestedAtMs > 0 && Date.now() - session.resizeRequestedAtMs >= 250);
      if (!resizeSettled) return;
    }
    session.firstFrameEmitted = true;
    session.awaitingResizeForFirstFrame = false;
    this.stopStartupPoll(session);
    this.emitDiscrete(session, 'firstFrame');
  }

  private startStartupPoll(session: OhosPlayerSession): void {
    this.stopStartupPoll(session);
    if (this.mpvNotifyEnabled) return;
    session.startupPollStartedAtMs = Date.now();
    session.startupPollId = setInterval((): void => {
      if (
        session.released ||
        !session.useMpv ||
        session.firstFrameEmitted ||
        session.mpvLoadFailed ||
        Date.now() - session.startupPollStartedAtMs > 4000
      ) {
        this.stopStartupPoll(session);
        return;
      }
      if (session.mpvHandle > 0 && session.mpvOpened) {
        this.pollMpvSession(session);
      }
    }, 40);
  }

  private stopStartupPoll(session: OhosPlayerSession): void {
    if (session.startupPollId >= 0) {
      clearInterval(session.startupPollId);
      session.startupPollId = -1;
    }
  }

  private onMpvLoaded(session: OhosPlayerSession, nativePaused: boolean): void {
    if (session.loaded) return;
    session.loaded = true;
    session.mpvLoadFailed = false;
    session.buffering = false;
    this.emitDiscrete(session, 'ready');
    if (
      session.mpvHandle > 0 &&
      session.mpvOpened &&
      (session.pendingSeekRequestId > 0 || session.pendingSeekAtMs > 0)
    ) {
      const reqId: number = session.pendingSeekRequestId;
      const targetSec: number = Math.max(0, session.pendingStartMs / 1000);
      const precise: boolean = session.pendingSeekPrecise;
      session.pendingSeekAtMs = reqId > 0 ? Date.now() : 0;
      try {
        bilimpv.seek(session.mpvHandle, targetSec, reqId, precise);
        this.touchSessionPoll(session, 3000);
      } catch (_) {
        session.pendingSeekRequestId = 0;
        session.pendingSeekAtMs = 0;
        this.emitDiscrete(session, 'seekDone', 0, '', reqId, targetSec);
      }
    }
    if (session.autoPlay && !session.paused && !session.mpvAutoPlayDispatched && session.mpvHandle > 0) {
      session.mpvAutoPlayDispatched = true;
      if (!nativePaused) {
        session.mpvPlayObserved = true;
      } else {
        try {
          bilimpv.play(session.mpvHandle);
        } catch (_) {}
      }
    }
  }

  private handleMpvError(session: OhosPlayerSession, errorCode: number, message: string): boolean {
    const isOutputFailure: boolean =
      errorCode === MPV_ERROR_VO_INIT_FAILED ||
      errorCode === MPV_ERROR_AO_INIT_FAILED ||
      errorCode === MPV_ERROR_UNINITIALIZED ||
      errorCode === MPV_ERROR_EVENT_QUEUE_FULL;
    if (isOutputFailure) {
      session.mpvFailedOutput = true;
    }
    if (isOutputFailure && !session.firstFrameEmitted && !session.mpvFallbackTriggered) {
      this.fallbackSessionToAvPlayer(session, 'mpv output error ' + String(errorCode)).catch((): void => {});
      return true;
    }
    this.emitDiscrete(session, 'error', errorCode !== 0 ? errorCode : -4, message);
    return false;
  }

  private normalizeMpvUrl(url: string): string {
    if (url.startsWith('file://')) {
      const raw: string = url.substring(7);
      try {
        return decodeURIComponent(raw);
      } catch (_) {
        return raw;
      }
    }
    return url;
  }

  private sanitizeProxy(proxy: string): string {
    const trimmed: string = proxy.trim();
    if (!trimmed.startsWith('http://') || trimmed.length <= 7) return '';
    for (let i: number = 0; i < trimmed.length; i++) {
      const code: number = trimmed.charCodeAt(i);
      if (code <= 0x20 || code === 0x7f) return '';
    }
    return trimmed;
  }

  private formatMpvHeaders(headers: Record<string, string>): Array<string> {
    const lines: Array<string> = [];
    const keys: Array<string> = Object.keys(headers);
    for (let i: number = 0; i < keys.length && lines.length < 32; i++) {
      const k: string = keys[i].replace(/[\r\n\0]/g, '').trim();
      const v: string = headers[keys[i]].replace(/[\r\n\0]/g, '').trim();
      if (k.length === 0 || v.length === 0) continue;
      const line: string = k + ': ' + v;
      if (line.length <= 8192) {
        lines.push(line);
      }
    }
    return lines;
  }

  private async releaseMpvHandle(session: OhosPlayerSession): Promise<void> {
    if (session.mpvReleasePromise !== null) {
      try {
        await session.mpvReleasePromise;
      } catch (_) {}
    }
    const handle: number = session.mpvHandle;
    session.mpvHandle = 0;
    if (handle > 0) {
      this.mpvHandleToSession.delete(handle);
    }
    session.mpvOpened = false;
    session.mpvAutoPlayDispatched = false;
    session.mpvPlayObserved = false;
    session.mpvLoadFailed = false;
    session.mpvSentAudioOnly = false;
    session.mpvAudioOnlyActive = false;
    session.mpvNativeEof = false;
    session.mpvSentLavfiComplex = '';
    session.mpvSentAudioFilter = '';
    session.mpvSentHwdecOption = '';
    session.mpvSentRate = 1.0;
    session.mpvSentVolume = 1.0;
    if (handle > 0) {
      const relPromise: Promise<void> = (async (): Promise<void> => {
        try {
          await bilimpv.release(handle);
        } catch (_) {}
      })();
      session.mpvReleasePromise = relPromise;
      try {
        await relPromise;
      } finally {
        if (session.mpvReleasePromise === relPromise) {
          session.mpvReleasePromise = null;
        }
      }
    }
  }

  // ---- AVPlayer runtime fallback path ----

  private async prepareCurrentCandidate(
    session: OhosPlayerSession,
    sourceVersion: number,
  ): Promise<void> {
    await this.disposePlayers(session, true);
    if (session.released || session.sourceVersion !== sourceVersion) return;

    session.loaded = false;
    session.eof = false;
    session.mpvNativeEof = false;
    session.mpvAudioOnlyActive = false;
    session.buffering = true;
    session.width = 0;
    session.height = 0;
    session.hasEmittedState = false;
    session.videoPrepared = false;
    session.audioPrepared = false;
    session.videoPlayerState = 'idle';
    session.audioPlayerState = 'idle';
    if (session.pendingSeekRequestId > 0 || session.pendingSeekAtMs > 0) {
      session.avPendingSeek = true;
    }
    session.avAudioPendingSeek = false;
    session.avAudioSeekTargetMs = 0;
    session.avAudioSeekAtMs = 0;
    session.lastAvTimeUpdateMs = -1;
    session.avAudioBuffering = false;
    session.avVideoErrorEmitted = false;
    session.avAudioErrorEmitted = false;
    session.avPausedByInterrupt = false;
    session.pausedByAudioSessionDeactivated = false;
    session.avDucked = false;
    session.firstFrameEmitted = false;
    session.positionMs = session.pendingStartMs;
    session.bufferedMs = session.pendingStartMs;
    session.audioPositionMs = session.pendingStartMs;
    session.hwdec = 'ohos_avplayer';

    const videoUrl: string = session.videoCandidates[session.videoCandidateIndex] ?? '';
    const audioUrl: string =
      session.audioCandidateIndex < session.audioCandidates.length
        ? session.audioCandidates[session.audioCandidateIndex]
        : '';

    if (videoUrl.length === 0) {
      this.emitDiscrete(session, 'error', -1, '播放地址为空');
      return;
    }

    const vp: media.AVPlayer = await media.createAVPlayer();
    if (session.released || session.sourceVersion !== sourceVersion) {
      try { await vp.release(); } catch (_) {}
      return;
    }
    session.videoPlayer = vp;

    try {
      if (audioUrl.length > 0) {
        const ap: media.AVPlayer = await media.createAVPlayer();
        if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) {
          try { await ap.release(); } catch (_) {}
          return;
        }
        session.audioPlayer = ap;
        this.bindAudioPlayer(session, ap, audioUrl, session.headers, sourceVersion);
      }

      this.bindVideoPlayer(session, vp, sourceVersion);
      this.armAvStallWatchdog(session, sourceVersion, AV_STALL_TIMEOUT_MS);
      await this.assignSource(session, vp, videoUrl, session.headers, sourceVersion);
    } catch (err) {
      if (session.videoPlayer === vp) {
        await this.disposePlayers(session);
      }
      throw err instanceof Error ? err : new Error(String(err));
    }
    this.ensureTicker();
    this.emitState(session);
  }

  private tryBackupCandidate(
    session: OhosPlayerSession,
    sourceVersion: number,
    failedTrack: 'video' | 'audio' | 'both' = 'both',
  ): boolean {
    if (session.released || session.sourceVersion !== sourceVersion) return false;
    const hasNextVideo: boolean = session.videoCandidateIndex + 1 < session.videoCandidates.length;
    const hasNextAudio: boolean = session.audioCandidateIndex + 1 < session.audioCandidates.length;
    if (failedTrack === 'video' && !hasNextVideo) return false;
    if (failedTrack === 'audio' && !hasNextAudio) return false;
    if (!hasNextVideo && !hasNextAudio) return false;
    if (hasNextVideo) session.videoCandidateIndex++;
    if (hasNextAudio) session.audioCandidateIndex++;
    if (session.positionMs > 0) {
      session.pendingStartMs = session.positionMs;
    }
    this.prepareCurrentCandidate(session, sourceVersion).catch((err: Object): void => {
      if (!session.released && session.sourceVersion === sourceVersion) {
        this.emitTerminalAvVideoError(session, -4, String(err));
      }
    });
    return true;
  }

  private getEffectiveAvVolume(session: OhosPlayerSession): number {
    return session.avDucked ? Math.max(0, Math.min(1, session.volume * 0.25)) : session.volume;
  }

  private clearAvStallWatchdog(session: OhosPlayerSession): void {
    if (session.avStallTimerId >= 0) {
      clearTimeout(session.avStallTimerId);
      session.avStallTimerId = -1;
    }
  }

  private armAvStallWatchdog(
    session: OhosPlayerSession,
    sourceVersion: number,
    timeoutMs: number = AV_STALL_TIMEOUT_MS,
  ): void {
    this.clearAvStallWatchdog(session);
    if (session.released || session.sourceVersion !== sourceVersion) return;
    session.avStallTimerId = setTimeout((): void => {
      session.avStallTimerId = -1;
      if (
        session.released ||
        session.sourceVersion !== sourceVersion ||
        session.useMpv ||
        session.paused ||
        (session.videoPrepared && !session.buffering && !session.avAudioBuffering)
      ) {
        return;
      }
      hilog.warn(
        LOG_DOMAIN,
        LOG_TAG,
        'AVPlayer stall watchdog expired session=%{public}d prepared=%{public}s buffering=%{public}s audioBuffering=%{public}s',
        session.sessionId,
        String(session.videoPrepared),
        String(session.buffering),
        String(session.avAudioBuffering),
      );
      if (this.tryBackupCandidate(session, sourceVersion, 'both')) {
        return;
      }
      if (session.avVideoErrorEmitted) return;
      session.avVideoErrorEmitted = true;
      this.pausePlayers(session);
      session.paused = true;
      session.buffering = false;
      session.avAudioBuffering = false;
      this.emitState(session);
      this.emitDiscrete(session, 'error', -14, 'AVPlayer buffering stall timeout');
    }, timeoutMs);
  }

  private emitTerminalAvVideoError(
    session: OhosPlayerSession,
    code: number,
    message: string,
  ): void {
    if (session.avVideoErrorEmitted) return;
    session.avVideoErrorEmitted = true;
    this.clearAudioWaitTimer(session);
    this.clearAvStallWatchdog(session);
    this.pausePlayerSafe(session, session.audioPlayer);
    session.paused = true;
    session.buffering = false;
    session.avAudioBuffering = false;
    this.emitState(session);
    this.emitDiscrete(session, 'error', code, message);
  }

  private handleAudioPlayerFailure(
    session: OhosPlayerSession,
    sourceVersion: number,
    code: number,
    rawMsg: string,
  ): void {
    if (session.released || session.sourceVersion !== sourceVersion) return;
    if (session.avAudioErrorEmitted) return;
    this.clearAudioWaitTimer(session);
    if (this.tryBackupCandidate(session, sourceVersion, 'audio')) {
      return;
    }
    const failedAp: media.AVPlayer | null = session.audioPlayer;
    const failedAudioFd: number = session.audioFd;
    session.audioPlayer = null;
    session.audioFd = -1;
    session.audioPlayerState = 'idle';
    session.audioPrepared = false;
    session.avAudioBuffering = false;
    session.avAudioPendingSeek = false;
    session.avAudioSeekTargetMs = 0;
    session.avAudioSeekAtMs = 0;
    if (failedAp !== null) {
      try { failedAp.off('stateChange'); } catch (_) {}
      try { failedAp.off('seekDone'); } catch (_) {}
      try { failedAp.off('timeUpdate'); } catch (_) {}
      try { failedAp.off('bufferingUpdate'); } catch (_) {}
      try { failedAp.off('error'); } catch (_) {}
      try { failedAp.off('audioInterrupt'); } catch (_) {}
      failedAp.release().catch((): void => {}).finally((): void => {
        if (failedAudioFd >= 0) {
          try { fs.closeSync(failedAudioFd); } catch (_) {}
        }
      });
    } else if (failedAudioFd >= 0) {
      try { fs.closeSync(failedAudioFd); } catch (_) {}
    }
    if (!session.buffering) {
      this.clearAvStallWatchdog(session);
    }
    session.avAudioErrorEmitted = true;
    const detail: string = rawMsg.length > 0 ? rawMsg : 'AVPlayer audio error';
    this.emitState(session);
    this.emitDiscrete(session, 'error', code, '音轨加载失败: ' + detail);
    if (!session.paused && session.videoPrepared && !session.buffering) {
      this.playPlayerSafe(session, session.videoPlayer);
    }
  }

  private handleAvAudioInterrupt(
    session: OhosPlayerSession,
    sourceVersion: number,
    info: audio.InterruptEvent,
  ): void {
    if (session.released || session.sourceVersion !== sourceVersion) return;
    const hint: audio.InterruptHint = info.hintType;
    if (
      hint === audio.InterruptHint.INTERRUPT_HINT_PAUSE ||
      hint === audio.InterruptHint.INTERRUPT_HINT_STOP
    ) {
      if (session.paused) {
        if (
          hint === audio.InterruptHint.INTERRUPT_HINT_PAUSE &&
          session.pausedByAudioSessionDeactivated
        ) {
          session.avPausedByInterrupt = true;
          session.pausedByAudioSessionDeactivated = false;
        } else if (hint === audio.InterruptHint.INTERRUPT_HINT_STOP) {
          session.avPausedByInterrupt = false;
          session.pausedByAudioSessionDeactivated = false;
        }
        return;
      }
      session.avPausedByInterrupt =
        hint === audio.InterruptHint.INTERRUPT_HINT_PAUSE;
      session.pausedByAudioSessionDeactivated = false;
      session.paused = true;
      session.autoPlay = false;
      this.pausePlayers(session);
      this.emitState(session);
    } else if (hint === audio.InterruptHint.INTERRUPT_HINT_DUCK) {
      if (session.avDucked) return;
      session.avDucked = true;
      const duckVol: number = this.getEffectiveAvVolume(session);
      if (session.audioPlayer !== null) {
        this.setVolumeSafe(session, session.audioPlayer, duckVol);
      } else {
        this.setVolumeSafe(session, session.videoPlayer, duckVol);
      }
    } else if (hint === audio.InterruptHint.INTERRUPT_HINT_UNDUCK) {
      if (!session.avDucked) return;
      session.avDucked = false;
      if (session.audioPlayer !== null) {
        this.setVolumeSafe(session, session.audioPlayer, session.volume);
      } else {
        this.setVolumeSafe(session, session.videoPlayer, session.volume);
      }
    } else if (hint === audio.InterruptHint.INTERRUPT_HINT_RESUME) {
      if (session.avPausedByInterrupt && session.paused) {
        session.avPausedByInterrupt = false;
        session.paused = false;
        session.autoPlay = true;
        this.playPlayers(session);
        if (!session.videoPrepared || session.buffering || session.avAudioBuffering) {
          this.armAvStallWatchdog(session, session.sourceVersion, AV_STALL_TIMEOUT_MS);
        }
        this.ensureTicker();
        this.emitState(session);
      }
    }
  }

  private bindVideoPlayer(
    session: OhosPlayerSession,
    vp: media.AVPlayer,
    sourceVersion: number,
  ): void {
    vp.on('stateChange', (state: string): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      session.videoPlayerState = state;
      if (state === 'initialized') {
        vp.surfaceId = session.surfaceId;
        vp.prepare().catch((err: Object): void => {
          if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
          if (session.avVideoErrorEmitted) return;
          const errRec: Record<string, Object> = err as Record<string, Object>;
          const code: number = this.readNumber(errRec['code'], -3);
          const rawMsg: string = this.readString(errRec['message']);
          const msg: string = rawMsg.length > 0 ? rawMsg : String(err);
          if (this.isUnsupportedCodecError(code, msg)) {
            this.emitTerminalAvVideoError(session, code, this.normalizeCodecErrorMessage(code, msg));
            return;
          }
          if (!this.tryBackupCandidate(session, sourceVersion, 'video')) {
            this.emitTerminalAvVideoError(session, code, msg);
          }
        });
      } else if (state === 'prepared') {
        session.videoPrepared = true;
        session.loaded = true;
        session.buffering = false;
        if (!session.avAudioBuffering) {
          this.clearAvStallWatchdog(session);
        }
        session.durationMs = vp.duration > 0 ? vp.duration : 0;
        session.width = vp.width > 0 ? vp.width : session.width;
        session.height = vp.height > 0 ? vp.height : session.height;
        if (session.width > 0 && session.height > 0) {
          this.syncSurfaceToVideoDimensions(session, session.width, session.height);
        }
        try {
          vp.videoScaleType = media.VideoScaleType.VIDEO_SCALE_TYPE_FIT;
        } catch (_) {}
        this.setVolumeSafe(
          session,
          vp,
          session.audioPlayer !== null ? 0 : this.getEffectiveAvVolume(session),
        );
        if (session.rate !== 1.0) {
          this.setSpeedSafe(session, vp, this.mapSpeed(session.rate));
        }
        const startSeekMs: number = session.pendingStartMs;
        session.pendingStartMs = 0;
        if (startSeekMs > 0 || session.avPendingSeek) {
          const targetSeekMs: number = startSeekMs > 0 ? startSeekMs : session.pendingSeekTargetMs;
          const sought: boolean = this.seekPlayerSafe(session, vp, targetSeekMs);
          if (!sought && session.avPendingSeek) {
            const reqId: number = session.pendingSeekRequestId;
            session.avPendingSeek = false;
            session.pendingSeekRequestId = 0;
            session.pendingSeekAtMs = 0;
            this.emitDiscrete(session, 'seekDone', 0, '', reqId, session.positionMs / 1000);
          }
        }
        this.emitDiscrete(session, 'ready');
        if (session.autoPlay && !session.paused) {
          if (session.audioPlayer === null || session.audioPrepared) {
            this.clearAudioWaitTimer(session);
            this.playPlayers(session);
          } else {
            this.clearAudioWaitTimer(session);
            session.audioWaitTimerId = setTimeout((): void => {
              session.audioWaitTimerId = -1;
              if (!session.released && session.sourceVersion === sourceVersion && !session.paused) {
                this.playPlayers(session);
              }
            }, 1200);
          }
        }
        this.emitState(session);
      } else if (state === 'playing') {
        session.paused = false;
        session.avPausedByInterrupt = false;
        session.pausedByAudioSessionDeactivated = false;
        if (!session.buffering && !session.avAudioBuffering) {
          this.clearAvStallWatchdog(session);
        }
        if (
          !session.firstFrameEmitted &&
          (session.audioOnly || (session.width === 0 && session.height === 0))
        ) {
          session.firstFrameEmitted = true;
          this.emitDiscrete(session, 'firstFrame');
        }
        this.ensureTicker();
        this.emitState(session);
      } else if (state === 'paused') {
        if (
          !session.avAudioBuffering &&
          !(this.appBackgrounded && session.audioPlayer !== null && session.audioPlayerState === 'playing')
        ) {
          session.paused = true;
          this.clearAvStallWatchdog(session);
          this.emitState(session);
        }
      } else if (state === 'completed') {
        session.eof = true;
        session.paused = true;
        this.clearAvStallWatchdog(session);
        this.pausePlayerSafe(session, session.audioPlayer);
        this.emitDiscrete(session, 'eof');
        this.emitState(session);
      } else if (state === 'error') {
        if (session.avVideoErrorEmitted) return;
        if (!this.tryBackupCandidate(session, sourceVersion, 'video')) {
          this.emitTerminalAvVideoError(session, -4, 'AVPlayer error state');
        }
      }
    });

    vp.on('startRenderFrame', (): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      session.buffering = false;
      if (!session.avAudioBuffering) {
        this.clearAvStallWatchdog(session);
      }
      if (!session.firstFrameEmitted) {
        session.firstFrameEmitted = true;
        this.emitDiscrete(session, 'firstFrame');
      }
      this.emitState(session);
    });

    vp.on('seekDone', (seekDoneTime: number): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      const landedMs: number = Number.isFinite(seekDoneTime) && seekDoneTime >= 0
        ? seekDoneTime
        : session.positionMs;
      session.positionMs = landedMs;
      session.lastAvTimeUpdateMs = landedMs;
      const ap: media.AVPlayer | null = session.audioPlayer;
      if (ap !== null && session.audioPrepared) {
        this.clearStaleAvAudioPendingSeek(session);
        const expectedAudioMs: number = session.avAudioPendingSeek
          ? session.avAudioSeekTargetMs
          : session.audioPositionMs;
        if (Math.abs(landedMs - expectedAudioMs) > 250) {
          const soughtAudio: boolean = this.seekPlayerSafe(session, ap, landedMs);
          if (soughtAudio) {
            session.avAudioPendingSeek = true;
            session.avAudioSeekTargetMs = landedMs;
            session.avAudioSeekAtMs = Date.now();
          }
          session.audioPositionMs = landedMs;
          session.lastAudioSyncAtMs = Date.now();
        }
        if (!session.paused && !session.buffering && !session.avAudioBuffering) {
          this.playPlayerSafe(session, ap);
        }
      }
      if (session.avPendingSeek) {
        session.avPendingSeek = false;
        const reqId: number = session.pendingSeekRequestId;
        session.pendingSeekRequestId = 0;
        session.pendingSeekAtMs = 0;
        this.emitDiscrete(session, 'seekDone', 0, '', reqId, landedMs / 1000);
      }
      this.emitState(session);
    });

    vp.on('timeUpdate', (ms: number): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      const safeMs: number = Number.isFinite(ms) && ms >= 0 ? ms : 0;
      if (session.avPendingSeek) {
        if (session.pendingSeekAtMs > 0 && Date.now() - session.pendingSeekAtMs >= 2500) {
          session.avPendingSeek = false;
          session.pendingSeekRequestId = 0;
          session.pendingSeekAtMs = 0;
        } else {
          return;
        }
      }
      const prevMs: number = session.lastAvTimeUpdateMs;
      const progressed: boolean = !session.paused && prevMs >= 0 && safeMs > prevMs + 250;
      if (prevMs < 0 || safeMs < prevMs || progressed) {
        session.lastAvTimeUpdateMs = safeMs;
      }
      session.positionMs = safeMs;
      if (progressed) {
        let stateChanged: boolean = false;
        if (session.buffering) {
          session.buffering = false;
          if (!session.avAudioBuffering) {
            this.clearAvStallWatchdog(session);
          }
          if (!session.paused && session.audioPrepared && !session.avAudioBuffering) {
            this.playPlayerSafe(session, session.audioPlayer);
          }
          stateChanged = true;
        }
        if (!session.firstFrameEmitted && safeMs > 0) {
          session.firstFrameEmitted = true;
          this.emitDiscrete(session, 'firstFrame');
          stateChanged = true;
        }
        if (stateChanged) {
          this.emitState(session);
        }
      }
      const ap: media.AVPlayer | null = session.audioPlayer;
      this.clearStaleAvAudioPendingSeek(session);
      if (
        ap !== null &&
        session.audioPrepared &&
        !session.paused &&
        !session.buffering &&
        !session.avAudioBuffering &&
        !session.avAudioPendingSeek
      ) {
        const drift: number = Math.abs(session.positionMs - session.audioPositionMs);
        if (drift > 450) {
          const now: number = Date.now();
          if (now - session.lastAudioSyncAtMs > 2500 && this.getCachedAvState(session, ap) === 'playing') {
            session.lastAudioSyncAtMs = now;
            if (this.seekPlayerSafe(session, ap, session.positionMs)) {
              session.avAudioPendingSeek = true;
              session.avAudioSeekTargetMs = session.positionMs;
              session.avAudioSeekAtMs = now;
              session.audioPositionMs = session.positionMs;
            }
          }
        }
      }
    });

    vp.on('videoSizeChange', (w: number, h: number): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      session.width = w;
      session.height = h;
      if (w > 0 && h > 0) {
        this.syncSurfaceToVideoDimensions(session, w, h);
      }
      this.emitState(session);
    });

    vp.on('bufferingUpdate', (infoType: media.BufferingInfoType, value: number): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      if (infoType === media.BufferingInfoType.BUFFERING_START) {
        session.buffering = true;
        session.lastAvTimeUpdateMs = session.positionMs;
        if (!session.paused) {
          this.armAvStallWatchdog(session, sourceVersion, AV_STALL_TIMEOUT_MS);
        }
        this.ensureTicker();
        this.pausePlayerSafe(session, session.audioPlayer);
        this.emitState(session);
      } else if (infoType === media.BufferingInfoType.BUFFERING_END) {
        session.buffering = false;
        if (!session.avAudioBuffering) {
          this.clearAvStallWatchdog(session);
        }
        if (!session.paused && session.audioPrepared && !session.avAudioBuffering) {
          this.playPlayerSafe(session, session.audioPlayer);
        }
        this.emitState(session);
      } else if (infoType === media.BufferingInfoType.CACHED_DURATION && value >= 0) {
        session.bufferedMs = session.positionMs + value;
      }
    });

    vp.on('error', (err): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      if (session.avVideoErrorEmitted) return;
      const code: number = err.code ?? -4;
      if (code === 801 || code === 5400102) return;
      const rawMsg: string = err.message ?? 'AVPlayer error';
      if (this.isUnsupportedCodecError(code, rawMsg)) {
        this.emitTerminalAvVideoError(
          session,
          code,
          this.normalizeCodecErrorMessage(code, rawMsg),
        );
        return;
      }
      if (this.tryBackupCandidate(session, sourceVersion, 'video')) return;
      this.emitTerminalAvVideoError(session, code, rawMsg);
    });

    try {
      vp.on('audioInterrupt', (info: audio.InterruptEvent): void => {
        if (session.videoPlayer !== vp) return;
        this.handleAvAudioInterrupt(session, sourceVersion, info);
      });
    } catch (_) {}
  }

  private clearStaleAvAudioPendingSeek(session: OhosPlayerSession): void {
    if (
      session.avAudioPendingSeek &&
      session.avAudioSeekAtMs > 0 &&
      Date.now() - session.avAudioSeekAtMs >= 2500
    ) {
      session.avAudioPendingSeek = false;
      session.avAudioSeekAtMs = 0;
    }
  }

  private bindAudioPlayer(
    session: OhosPlayerSession,
    ap: media.AVPlayer,
    audioUrl: string,
    headers: Record<string, string>,
    sourceVersion: number,
  ): void {
    ap.on('stateChange', (state: string): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.audioPlayer !== ap) return;
      session.audioPlayerState = state;
      if (state === 'initialized') {
        ap.prepare().catch((err: Object): void => {
          if (session.released || session.sourceVersion !== sourceVersion || session.audioPlayer !== ap) return;
          const errRec: Record<string, Object> = err as Record<string, Object>;
          const code: number = this.readNumber(errRec['code'], -5);
          const msgRaw: string = this.readString(errRec['message']);
          const rawMsg: string = msgRaw.length > 0 ? msgRaw : String(err);
          this.handleAudioPlayerFailure(session, sourceVersion, code, rawMsg);
        });
      } else if (state === 'prepared') {
        session.audioPrepared = true;
        session.avAudioBuffering = false;
        this.clearAudioWaitTimer(session);
        this.setVolumeSafe(session, ap, this.getEffectiveAvVolume(session));
        if (session.rate !== 1.0) {
          this.setSpeedSafe(session, ap, this.mapSpeed(session.rate));
        }
        const targetMs: number = session.videoPrepared ? session.positionMs : session.pendingStartMs;
        if (targetMs > 150 && this.seekPlayerSafe(session, ap, targetMs)) {
          session.avAudioPendingSeek = true;
          session.avAudioSeekTargetMs = targetMs;
          session.avAudioSeekAtMs = Date.now();
          session.audioPositionMs = targetMs;
        }
        if (!session.paused && session.videoPrepared && !session.buffering) {
          this.playPlayers(session);
        }
      } else if (state === 'error') {
        this.handleAudioPlayerFailure(session, sourceVersion, -5, 'AVPlayer audio error state');
      }
    });

    ap.on('seekDone', (seekDoneTime: number): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.audioPlayer !== ap) return;
      const wasAudioBuffering: boolean = session.avAudioBuffering;
      session.avAudioPendingSeek = false;
      session.avAudioSeekAtMs = 0;
      session.avAudioBuffering = false;
      if (wasAudioBuffering && !session.buffering) {
        this.clearAvStallWatchdog(session);
      }
      if (Number.isFinite(seekDoneTime) && seekDoneTime >= 0) {
        session.audioPositionMs = seekDoneTime;
      }
      if (!session.paused && !session.buffering && !session.avAudioBuffering) {
        this.playPlayerSafe(session, ap);
        if (wasAudioBuffering && session.videoPrepared) {
          this.playPlayerSafe(session, session.videoPlayer);
        }
      }
      if (wasAudioBuffering) {
        this.emitState(session);
      }
    });

    ap.on('timeUpdate', (ms: number): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.audioPlayer !== ap) return;
      this.clearStaleAvAudioPendingSeek(session);
      if (session.avAudioPendingSeek) {
        return;
      }
      session.audioPositionMs = Number.isFinite(ms) && ms >= 0 ? ms : 0;
    });

    ap.on('bufferingUpdate', (infoType: media.BufferingInfoType, _value: number): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.audioPlayer !== ap) return;
      if (infoType === media.BufferingInfoType.BUFFERING_START) {
        this.clearStaleAvAudioPendingSeek(session);
        if (session.avAudioPendingSeek) return;
        session.avAudioBuffering = true;
        if (!session.paused) {
          this.armAvStallWatchdog(session, sourceVersion, AV_STALL_TIMEOUT_MS);
        }
        this.ensureTicker();
        this.pausePlayerSafe(session, session.videoPlayer);
        this.emitState(session);
      } else if (infoType === media.BufferingInfoType.BUFFERING_END) {
        session.avAudioBuffering = false;
        if (!session.buffering) {
          this.clearAvStallWatchdog(session);
        }
        if (!session.paused && session.videoPrepared && !session.buffering) {
          this.playPlayerSafe(session, session.videoPlayer);
        }
        this.emitState(session);
      }
    });

    ap.on('error', (err): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.audioPlayer !== ap) return;
      const code: number = err.code ?? -5;
      if (code === 801 || code === 5400102) return;
      const rawMsg: string = err.message ?? 'AVPlayer audio error';
      this.handleAudioPlayerFailure(session, sourceVersion, code, rawMsg);
    });

    try {
      ap.on('audioInterrupt', (info: audio.InterruptEvent): void => {
        if (session.audioPlayer !== ap) return;
        this.handleAvAudioInterrupt(session, sourceVersion, info);
      });
    } catch (_) {}

    this.assignSource(session, ap, audioUrl, headers, sourceVersion).catch((err: Object): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.audioPlayer !== ap) return;
      const errRec: Record<string, Object> = err as Record<string, Object>;
      const code: number = this.readNumber(errRec['code'], -5);
      const msgRaw: string = this.readString(errRec['message']);
      const rawMsg: string = msgRaw.length > 0 ? msgRaw : String(err);
      this.handleAudioPlayerFailure(session, sourceVersion, code, rawMsg);
    });
  }

  private async assignSource(
    session: OhosPlayerSession,
    player: media.AVPlayer,
    url: string,
    headers: Record<string, string>,
    sourceVersion: number,
  ): Promise<void> {
    if (session.released || session.sourceVersion !== sourceVersion) return;
    if (url.startsWith('http://') || url.startsWith('https://')) {
      const normalizedHeaders: Record<string, string> = this.normalizeHeaders(url, headers);
      const source: media.MediaSource = media.createMediaSourceWithUrl(url, normalizedHeaders);
      const strategy: media.PlaybackStrategy = {
        preferredBufferDuration: 15,
        showFirstFrameOnPrepare: true,
      };
      await player.setMediaSource(source, strategy);
    } else {
      const rawPath: string = url.startsWith('file://') ? url.substring(7) : url;
      let cleanPath: string = rawPath;
      if (url.startsWith('file://')) {
        try { cleanPath = decodeURIComponent(rawPath); } catch (_) {}
      }
      const file: fs.File = await fs.open(cleanPath, fs.OpenMode.READ_ONLY);
      if (
        session.released ||
        session.sourceVersion !== sourceVersion ||
        (player !== session.videoPlayer && player !== session.audioPlayer)
      ) {
        try { await fs.close(file); } catch (_) {}
        return;
      }
      try {
        if (player !== session.videoPlayer && player !== session.audioPlayer) {
          try { await fs.close(file); } catch (_) {}
          return;
        }
        player.url = 'fd://' + String(file.fd);
        if (player === session.videoPlayer) {
          if (session.videoFd >= 0) {
            try { fs.closeSync(session.videoFd); } catch (_) {}
          }
          session.videoFd = file.fd;
        } else if (player === session.audioPlayer) {
          if (session.audioFd >= 0) {
            try { fs.closeSync(session.audioFd); } catch (_) {}
          }
          session.audioFd = file.fd;
        } else {
          try { fs.closeSync(file.fd); } catch (_) {}
        }
      } catch (err) {
        try { await fs.close(file); } catch (_) {}
        throw err instanceof Error ? err : new Error(String(err));
      }
    }
  }

  private normalizeHeaders(url: string, rawHeaders: Record<string, string>): Record<string, string> {
    const out: Record<string, string> = {};
    const keys: Array<string> = Object.keys(rawHeaders);
    let hasUa: boolean = false;
    let hasReferer: boolean = false;
    for (let i: number = 0; i < keys.length; i++) {
      const k: string = keys[i];
      const v: string = rawHeaders[k];
      if (v.length === 0) continue;
      out[k] = v;
      const lower: string = k.toLowerCase();
      if (lower === 'user-agent') hasUa = true;
      if (lower === 'referer') hasReferer = true;
    }
    const lowerUrl: string = url.toLowerCase();
    const isBiliCdn: boolean =
      lowerUrl.includes('bilivideo.') ||
      lowerUrl.includes('hdslb.com') ||
      lowerUrl.includes('bilibili.com');
    if (!hasUa) {
      out['User-Agent'] =
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.2 Safari/605.1.15';
    }
    if (!hasReferer && isBiliCdn && keys.length === 0) {
      out['Referer'] = 'https://www.bilibili.com/';
      out['Origin'] = 'https://www.bilibili.com';
    }
    return out;
  }

  private isOperableState(state: string): boolean {
    return state === 'prepared' || state === 'playing' || state === 'paused' || state === 'completed';
  }

  private getCachedAvState(session: OhosPlayerSession, player: media.AVPlayer): string {
    if (player === session.videoPlayer) return session.videoPlayerState;
    if (player === session.audioPlayer) return session.audioPlayerState;
    return 'idle';
  }

  private playPlayerSafe(session: OhosPlayerSession, player: media.AVPlayer | null): void {
    if (player === null) return;
    const st: string = this.getCachedAvState(session, player);
    if (st === 'prepared' || st === 'paused' || st === 'completed') {
      try {
        player.play().catch((): void => {});
      } catch (_) {}
    }
  }

  private pausePlayerSafe(session: OhosPlayerSession, player: media.AVPlayer | null): void {
    if (player === null) return;
    if (this.getCachedAvState(session, player) === 'playing') {
      try {
        player.pause().catch((): void => {});
      } catch (_) {}
    }
  }

  private seekPlayerSafe(session: OhosPlayerSession, player: media.AVPlayer | null, ms: number): boolean {
    if (player === null) return false;
    if (this.isOperableState(this.getCachedAvState(session, player))) {
      try {
        player.seek(ms, media.SeekMode.SEEK_CLOSEST);
        return true;
      } catch (_) {}
    }
    return false;
  }

  private setSpeedSafe(session: OhosPlayerSession, player: media.AVPlayer | null, speed: media.PlaybackSpeed): void {
    if (player === null) return;
    if (this.isOperableState(this.getCachedAvState(session, player))) {
      try {
        player.setSpeed(speed);
      } catch (_) {}
    }
  }

  private setVolumeSafe(session: OhosPlayerSession, player: media.AVPlayer | null, volume: number): void {
    if (player === null) return;
    if (this.isOperableState(this.getCachedAvState(session, player))) {
      try {
        player.setVolume(volume);
      } catch (_) {}
    }
  }

  private clearAudioWaitTimer(session: OhosPlayerSession): void {
    if (session.audioWaitTimerId >= 0) {
      clearTimeout(session.audioWaitTimerId);
      session.audioWaitTimerId = -1;
    }
  }

  private playPlayers(session: OhosPlayerSession): void {
    if (!session.avAudioBuffering) {
      this.playPlayerSafe(session, session.videoPlayer);
    }
    if (session.audioPrepared && !session.buffering) {
      this.playPlayerSafe(session, session.audioPlayer);
    }
  }

  private pausePlayers(session: OhosPlayerSession): void {
    this.clearAudioWaitTimer(session);
    this.clearAvStallWatchdog(session);
    this.pausePlayerSafe(session, session.videoPlayer);
    this.pausePlayerSafe(session, session.audioPlayer);
  }

  private async captureSurfaceFrame(session: OhosPlayerSession): Promise<Uint8Array | null> {
    const captureW: number = session.surfaceWidth > 0 ? session.surfaceWidth : session.width;
    const captureH: number = session.surfaceHeight > 0 ? session.surfaceHeight : session.height;
    if (captureW <= 0 || captureH <= 0) return null;
    let pixelMap: image.PixelMap | null = null;
    let packer: image.ImagePacker | null = null;
    try {
      const region: image.Region = {
        x: 0,
        y: 0,
        size: { width: captureW, height: captureH },
      };
      pixelMap = await image.createPixelMapFromSurface(session.surfaceId, region);
      if (session.rotation === 90 || session.rotation === 180 || session.rotation === 270) {
        await pixelMap.rotate(session.rotation);
      }
      packer = image.createImagePacker();
      const buffer: ArrayBuffer = await packer.packToData(pixelMap, {
        format: 'image/png',
        quality: 95,
      });
      return new Uint8Array(buffer);
    } catch (_) {
      return null;
    } finally {
      if (packer !== null) {
        try { await packer.release(); } catch (_) {}
      }
      if (pixelMap !== null) {
        try { await pixelMap.release(); } catch (_) {}
      }
    }
  }

  private async disposePlayers(
    session: OhosPlayerSession,
    preservePendingSeek: boolean = false,
  ): Promise<void> {
    if (session.avReleasePromise !== null) {
      try {
        await session.avReleasePromise;
      } catch (_) {}
    }
    this.clearAudioWaitTimer(session);
    this.clearAvStallWatchdog(session);
    const vp: media.AVPlayer | null = session.videoPlayer;
    const ap: media.AVPlayer | null = session.audioPlayer;
    const vFd: number = session.videoFd;
    const aFd: number = session.audioFd;
    session.videoPlayer = null;
    session.audioPlayer = null;
    session.videoFd = -1;
    session.audioFd = -1;
    session.videoPlayerState = 'idle';
    session.audioPlayerState = 'idle';
    session.videoPrepared = false;
    session.audioPrepared = false;
    if (!preservePendingSeek) {
      session.avPendingSeek = false;
      session.pendingSeekRequestId = 0;
      session.pendingSeekAtMs = 0;
    }
    session.avAudioPendingSeek = false;
    session.avAudioSeekTargetMs = 0;
    session.avAudioSeekAtMs = 0;
    session.lastAvTimeUpdateMs = -1;
    session.avAudioBuffering = false;
    session.avVideoErrorEmitted = false;
    session.avAudioErrorEmitted = false;
    session.avPausedByInterrupt = false;
    session.pausedByAudioSessionDeactivated = false;
    session.avDucked = false;
    const releases: Array<Promise<void>> = [];
    if (vp !== null) {
      try { vp.off('stateChange'); } catch (_) {}
      try { vp.off('startRenderFrame'); } catch (_) {}
      try { vp.off('seekDone'); } catch (_) {}
      try { vp.off('timeUpdate'); } catch (_) {}
      try { vp.off('videoSizeChange'); } catch (_) {}
      try { vp.off('bufferingUpdate'); } catch (_) {}
      try { vp.off('error'); } catch (_) {}
      try { vp.off('audioInterrupt'); } catch (_) {}
      releases.push(vp.release().catch((): void => {}));
    }
    if (ap !== null) {
      try { ap.off('stateChange'); } catch (_) {}
      try { ap.off('seekDone'); } catch (_) {}
      try { ap.off('timeUpdate'); } catch (_) {}
      try { ap.off('bufferingUpdate'); } catch (_) {}
      try { ap.off('error'); } catch (_) {}
      try { ap.off('audioInterrupt'); } catch (_) {}
      releases.push(ap.release().catch((): void => {}));
    }
    if (releases.length > 0) {
      const releaseAll: Promise<void> = Promise.all(releases).then((): void => {});
      session.avReleasePromise = releaseAll;
      try {
        await releaseAll;
      } finally {
        if (session.avReleasePromise === releaseAll) {
          session.avReleasePromise = null;
        }
      }
    }
    if (vFd >= 0) {
      try { fs.closeSync(vFd); } catch (_) {}
    }
    if (aFd >= 0) {
      try { fs.closeSync(aFd); } catch (_) {}
    }
  }

  private async releaseSession(sid: number): Promise<void> {
    const session: OhosPlayerSession | undefined = this.sessions.get(sid);
    if (session === undefined) return;
    // Capture registry before async teardown so onDetachedFromEngine() nulling
    // this.textureRegistry cannot skip unregisterTexture() and leak native surfaces.
    const registry: TextureRegistry | null = this.textureRegistry;
    this.sessions.delete(sid);
    session.released = true;
    this.clearAudioWaitTimer(session);
    this.clearAvStallWatchdog(session);
    this.stopStartupPoll(session);
    // Wait for any in-flight native creation/open/release BEFORE unregistering
    // the Flutter SurfaceTexture so EGL never races teardown.
    if (session.mpvOpenPromise !== null) {
      try { await session.mpvOpenPromise; } catch (_) {}
    }
    if (session.mpvInitPromise !== null) {
      try {
        await session.mpvInitPromise;
      } catch (_) {}
      session.mpvInitPromise = null;
    }
    await this.releaseMpvHandle(session);
    await this.disposePlayers(session);
    try {
      registry?.unregisterTexture(session.textureId);
    } catch (_) {}
    if (this.sessions.size === 0) {
      this.stopTicker();
      this.clearPreloader();
    }
  }

  private touchSessionPoll(session: OhosPlayerSession, windowMs: number): void {
    const until: number = Date.now() + windowMs;
    if (until > session.pollUntilMs) {
      session.pollUntilMs = until;
    }
    this.ensureTicker();
  }

  private needsPolling(session: OhosPlayerSession, nowMs: number): boolean {
    if (session.released || session.stopped) return false;
    if (session.useMpv) {
      if (session.mpvHandle <= 0 || !session.mpvOpened || session.mpvFailedOutput) {
        return false;
      }
      if (this.mpvNotifyEnabled) {
        return (
          (!session.paused && !session.eof && session.loaded) ||
          session.buffering ||
          (!session.loaded && !session.mpvLoadFailed) ||
          (session.awaitingResizeForFirstFrame && !session.firstFrameEmitted) ||
          session.pendingSeekRequestId > 0 ||
          session.pendingPauseTarget !== null ||
          nowMs < session.pollUntilMs
        );
      }
      return (
        !session.paused ||
        session.buffering ||
        (!session.loaded && !session.mpvLoadFailed) ||
        (session.awaitingResizeForFirstFrame && !session.firstFrameEmitted) ||
        session.pendingSeekRequestId > 0 ||
        nowMs < session.pollUntilMs
      );
    }
    return !session.paused || session.buffering || session.avAudioBuffering;
  }

  private computeDesiredTickerIntervalMs(nowMs: number): number {
    let anyActive: boolean = false;
    let allAudioOnly: boolean = true;
    this.sessions.forEach((session: OhosPlayerSession): void => {
      if (!this.needsPolling(session, nowMs)) return;
      anyActive = true;
      if (!session.audioOnly) {
        allAudioOnly = false;
      }
    });
    if (!anyActive) return 0;
    if (this.appBackgrounded || allAudioOnly) return 1000;
    return 250;
  }

  private ensureTicker(): void {
    const nowMs: number = Date.now();
    const desiredMs: number = this.computeDesiredTickerIntervalMs(nowMs);
    if (desiredMs === 0) {
      this.stopTicker();
      return;
    }
    if (this.tickerId >= 0 && this.tickerIntervalMs === desiredMs) return;
    this.stopTicker();
    this.tickerIntervalMs = desiredMs;
    this.tickerId = setInterval((): void => {
      const tickNowMs: number = Date.now();
      this.sessions.forEach((session: OhosPlayerSession): void => {
        if (!this.needsPolling(session, tickNowMs)) return;
        if (session.useMpv && session.mpvHandle > 0 && session.mpvOpened && !session.mpvFailedOutput) {
          this.pollMpvSession(session);
        } else {
          this.emitState(session);
        }
      });
      const nextDesiredMs: number = this.computeDesiredTickerIntervalMs(tickNowMs);
      if (nextDesiredMs === 0) {
        this.stopTicker();
      } else if (nextDesiredMs !== this.tickerIntervalMs) {
        this.ensureTicker();
      }
    }, desiredMs);
  }

  private stopTicker(): void {
    if (this.tickerId >= 0) {
      clearInterval(this.tickerId);
      this.tickerId = -1;
    }
    this.tickerIntervalMs = 0;
  }

  private emitState(session: OhosPlayerSession): void {
    if (this.eventSink === null) return;
    const hwdecVal: string = session.hwdec.length > 0 ? session.hwdec : (session.useMpv ? 'libmpv' : 'ohos_avplayer');
    const bufferedMs: number = Math.max(session.positionMs, session.bufferedMs);
    const effectiveBuffering: boolean = session.buffering || session.avAudioBuffering;
    if (
      session.hasEmittedState &&
      session.lastEmittedSourceVersion === session.sourceVersion &&
      session.lastEmittedPosMs === session.positionMs &&
      session.lastEmittedDurMs === session.durationMs &&
      session.lastEmittedBufMs === bufferedMs &&
      session.lastEmittedWidth === session.width &&
      session.lastEmittedHeight === session.height &&
      session.lastEmittedRotation === session.rotation &&
      session.lastEmittedPaused === session.paused &&
      session.lastEmittedBuffering === effectiveBuffering &&
      session.lastEmittedEof === session.eof &&
      session.lastEmittedLoaded === session.loaded &&
      session.lastEmittedRate === session.rate &&
      session.lastEmittedHwdec === hwdecVal
    ) {
      return;
    }
    session.hasEmittedState = true;
    session.lastEmittedSourceVersion = session.sourceVersion;
    session.lastEmittedPosMs = session.positionMs;
    session.lastEmittedDurMs = session.durationMs;
    session.lastEmittedBufMs = bufferedMs;
    session.lastEmittedWidth = session.width;
    session.lastEmittedHeight = session.height;
    session.lastEmittedRotation = session.rotation;
    session.lastEmittedPaused = session.paused;
    session.lastEmittedBuffering = effectiveBuffering;
    session.lastEmittedEof = session.eof;
    session.lastEmittedLoaded = session.loaded;
    session.lastEmittedRate = session.rate;
    session.lastEmittedHwdec = hwdecVal;
    const payload: Record<string, Object> = {
      'sessionId': session.sessionId,
      'type': 'state',
      'sourceVersion': session.sourceVersion,
      'position': session.positionMs / 1000,
      'duration': session.durationMs / 1000,
      'bufferedSeconds': bufferedMs / 1000,
      'cacheSpeed': session.cacheSpeed,
      'width': session.width,
      'height': session.height,
      'videoRotation': session.rotation,
      'paused': session.paused,
      'buffering': effectiveBuffering,
      'eof': session.eof,
      'loaded': session.loaded,
      'preloaded': session.preloaded,
      'speed': session.rate,
      'hwdec': hwdecVal,
      'droppedFrames': session.droppedFrames,
      'videoFps': session.videoFps,
    };
    try {
      this.eventSink.success(payload);
    } catch (_) {}
  }

  private emitDiscrete(
    session: OhosPlayerSession,
    kind: string,
    errorCode: number = 0,
    errorMessage: string = '',
    requestId: number = 0,
    positionOverride: number = -1,
  ): void {
    if (this.eventSink === null) return;
    const payload: Record<string, Object> = {
      'sessionId': session.sessionId,
      'type': 'event',
      'kind': kind,
      'sourceVersion': session.sourceVersion,
      'position': positionOverride >= 0 ? positionOverride : session.positionMs / 1000,
      'duration': session.durationMs / 1000,
      'width': session.width,
      'height': session.height,
      'loaded': session.loaded,
      'requestId': requestId,
      'errorCode': errorCode,
      'errorMessage': errorMessage,
    };
    try {
      this.eventSink.success(payload);
    } catch (_) {}
  }

  private isEmulatorOrUnverifiedDevice(): boolean {
    try {
      const model: string = (deviceInfo.productModel ?? '').trim().toLowerCase();
      const hw: string = (deviceInfo.hardwareModel ?? '').trim().toLowerCase();
      const market: string = (deviceInfo.marketName ?? '').trim().toLowerCase();
      const series: string = (deviceInfo.productSeries ?? '').trim().toLowerCase();
      const software: string = (deviceInfo.softwareModel ?? '').trim().toLowerCase();
      const display: string = (deviceInfo.displayVersion ?? '').trim().toLowerCase();
      const abi: string = (deviceInfo.abiList ?? '').trim().toLowerCase();

      if (model.length === 0 || model === 'default') {
        return true;
      }
      const tokens: Array<string> = [model, hw, market, series, software, display];
      for (let i: number = 0; i < tokens.length; i++) {
        const value: string = tokens[i];
        if (
          value.includes('emulator') ||
          value.includes('simulator') ||
          value.includes('generic') ||
          value.includes('qemu')
        ) {
          return true;
        }
      }
      if (abi.includes('x86')) {
        return true;
      }
    } catch (_) {
      return true;
    }
    return false;
  }

  private async probeCodecCapabilitiesAsync(
    width: number,
    height: number,
    frameRate: number,
  ): Promise<Record<string, Object>> {
    // Primary path: run NDK OH_AVCodec_GetCapabilityByCategory + libmpv decoder-list
    // off the ArkTS UI thread via napi_async_work so first video open never stalls.
    if (this.isMpvModuleReady() && typeof bilimpv.codecCapabilitiesAsync === 'function') {
      try {
        const w: number = Math.max(1, Math.min(16384, Math.round(width)));
        const h: number = Math.max(1, Math.min(16384, Math.round(height)));
        const fps: number = Math.max(1, Math.min(1000, Math.round(frameRate)));
        const nativeCaps: MpvCodecCapabilities = await bilimpv.codecCapabilitiesAsync(w, h, fps);
        if (nativeCaps.ready) {
          const result: Record<string, Object> = {
            'ready': nativeCaps.ready,
            'avc': nativeCaps.avc,
            'hevc': nativeCaps.hevc,
            'av1': nativeCaps.av1,
            'avcHardware': nativeCaps.avcHardware,
            'hevcHardware': nativeCaps.hevcHardware,
            'av1Hardware': nativeCaps.av1Hardware,
          };
          return result;
        }
      } catch (err) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'bilimpv.codecCapabilitiesAsync failed: %{public}s', String(err));
      }
      return this.probeAvPlayerCodecCapabilities(width, height, frameRate);
    }
    return this.probeCodecCapabilities(width, height, frameRate);
  }

  private probeCodecCapabilities(
    width: number,
    height: number,
    frameRate: number,
  ): Record<string, Object> {
    // Primary path: real NDK OH_AVCodec_GetCapabilityByCategory + libmpv decoder-list.
    if (this.isMpvModuleReady() && typeof bilimpv.codecCapabilities === 'function') {
      try {
        const w: number = Math.max(1, Math.min(16384, Math.round(width)));
        const h: number = Math.max(1, Math.min(16384, Math.round(height)));
        const fps: number = Math.max(1, Math.min(1000, Math.round(frameRate)));
        const nativeCaps: MpvCodecCapabilities = bilimpv.codecCapabilities(w, h, fps);
        if (nativeCaps.ready) {
          const result: Record<string, Object> = {
            'ready': nativeCaps.ready,
            'avc': nativeCaps.avc,
            'hevc': nativeCaps.hevc,
            'av1': nativeCaps.av1,
            'avcHardware': nativeCaps.avcHardware,
            'hevcHardware': nativeCaps.hevcHardware,
            'av1Hardware': nativeCaps.av1Hardware,
          };
          return result;
        }
      } catch (err) {
        hilog.warn(LOG_DOMAIN, LOG_TAG, 'bilimpv.codecCapabilities failed: %{public}s', String(err));
      }
    }
    return this.probeAvPlayerCodecCapabilities(width, height, frameRate);
  }

  private probeAvPlayerCodecCapabilities(
    width: number,
    height: number,
    frameRate: number,
  ): Record<string, Object> {
    const isEmulator: boolean = this.isEmulatorOrUnverifiedDevice();
    let hasVideoDecoder: boolean = false;
    try {
      hasVideoDecoder = canIUse('SystemCapability.Multimedia.Media.VideoDecoder');
    } catch (_) {
      hasVideoDecoder = false;
    }
    const deviceType: string = (deviceInfo.deviceType ?? '').trim().toLowerCase();
    const isRealArmDevice: boolean =
      !isEmulator &&
      hasVideoDecoder &&
      (deviceType === 'phone' || deviceType === 'tablet' || deviceType === '2in1');
    const withinStandardHevcBudget: boolean =
      width <= 4096 && height <= 2160 && frameRate <= 60;
    const hevcSupported: boolean =
      isRealArmDevice && !this.hevcDecoderUnsupported && withinStandardHevcBudget;

    const caps: Record<string, Object> = {
      'ready': true,
      'avc': true,
      'hevc': hevcSupported,
      'av1': false,
      'avcHardware': true,
      'hevcHardware': hevcSupported,
      'av1Hardware': false,
    };
    return caps;
  }

  private isUnsupportedCodecError(code: number, message: string): boolean {
    if (code === 5400106) return true;
    const lower: string = message.toLowerCase();
    return (
      lower.includes('vid_dec_err') ||
      lower.includes('unsupport video decoder') ||
      lower.includes('unsupported format') ||
      lower.includes('unsupport') ||
      lower.includes('unsupported_codec')
    );
  }

  private normalizeCodecErrorMessage(code: number, rawMessage: string): string {
    const message: string = rawMessage.length > 0 ? rawMessage : 'AVPlayer error';
    if (this.isUnsupportedCodecError(code, message)) {
      const lower: string = message.toLowerCase();
      if (!lower.includes('video/avc') && !lower.includes('h264')) {
        this.hevcDecoderUnsupported = true;
      }
      if (!message.includes('UNSUPPORTED_CODEC')) {
        return 'UNSUPPORTED_CODEC: ' + message;
      }
    }
    return message;
  }

  private mapSpeed(rate: number): media.PlaybackSpeed {
    if (rate <= 0.6) return media.PlaybackSpeed.SPEED_FORWARD_0_50_X;
    if (rate <= 0.85) return media.PlaybackSpeed.SPEED_FORWARD_0_75_X;
    if (rate <= 1.12) return media.PlaybackSpeed.SPEED_FORWARD_1_00_X;
    if (rate <= 1.38) return media.PlaybackSpeed.SPEED_FORWARD_1_25_X;
    if (rate <= 1.62) return media.PlaybackSpeed.SPEED_FORWARD_1_50_X;
    if (rate <= 1.88) return media.PlaybackSpeed.SPEED_FORWARD_1_75_X;
    if (rate <= 2.5) return media.PlaybackSpeed.SPEED_FORWARD_2_00_X;
    return media.PlaybackSpeed.SPEED_FORWARD_3_00_X;
  }

  private readNumber(value: Object | null | undefined, fallback: number): number {
    return typeof value === 'number' && Number.isFinite(value) ? value : fallback;
  }

  private readString(value: Object | null | undefined): string {
    return typeof value === 'string' ? value : '';
  }

  private readBool(value: Object | null | undefined, fallback: boolean): boolean {
    return typeof value === 'boolean' ? value : fallback;
  }

  private mergeCandidates(primary: string, backups: Array<string>): Array<string> {
    const out: Array<string> = [];
    if (primary.length > 0) out.push(primary);
    for (let i: number = 0; i < backups.length; i++) {
      const b: string = backups[i];
      if (b.length > 0 && out.indexOf(b) === -1) {
        out.push(b);
      }
    }
    return out;
  }

  private readStringList(raw: Object | null | undefined): Array<string> {
    const out: Array<string> = [];
    if (Array.isArray(raw)) {
      for (let i: number = 0; i < raw.length; i++) {
        const item: Object = raw[i];
        if (typeof item === 'string' && item.length > 0) {
          out.push(item);
        }
      }
    }
    return out;
  }

  private readHeaders(raw: Object | null | undefined): Record<string, string> {
    const out: Record<string, string> = {};
    if (raw instanceof Map) {
      raw.forEach((val: Object, key: Object): void => {
        if (typeof key === 'string' && typeof val === 'string') {
          out[key] = val;
        }
      });
    } else if (raw !== null && raw !== undefined && typeof raw === 'object') {
      const rec: Record<string, Object> = raw as Record<string, Object>;
      const keys: Array<string> = Object.keys(rec);
      for (let i: number = 0; i < keys.length; i++) {
        const k: string = keys[i];
        const v: Object = rec[k];
        if (typeof v === 'string') out[k] = v;
      }
    }
    return out;
  }
}
