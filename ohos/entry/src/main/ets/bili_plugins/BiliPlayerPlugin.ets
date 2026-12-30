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
import { display } from '@kit.ArkUI';
import { media } from '@kit.MediaKit';
import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import bilimpv, { MpvCodecCapabilities, MpvEvent, MpvState } from 'libbilimpv.so';

const LOG_DOMAIN: number = 0x0000;
const LOG_TAG: string = 'BiliPlayerPlugin';
const DEFAULT_SURFACE_WIDTH: number = 1920;
const DEFAULT_SURFACE_HEIGHT: number = 1080;
const MPV_ERROR_EVENT_QUEUE_FULL: number = -1;
const MPV_ERROR_UNINITIALIZED: number = -3;
const MPV_ERROR_AO_INIT_FAILED: number = -14;
const MPV_ERROR_VO_INIT_FAILED: number = -15;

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

  // Surface buffer dimensions tracked for Flutter Texture + captureFrame
  surfaceWidth: number = DEFAULT_SURFACE_WIDTH;
  surfaceHeight: number = DEFAULT_SURFACE_HEIGHT;
  explicitViewportWidth: number = 0;
  explicitViewportHeight: number = 0;

  // AVPlayer fallback state
  videoPlayer: media.AVPlayer | null = null;
  audioPlayer: media.AVPlayer | null = null;
  videoPrepared: boolean = false;
  audioPrepared: boolean = false;
  audioWaitTimerId: number = -1;
  openFds: Array<number> = [];
  audioPositionMs: number = 0;
  lastAudioSyncAtMs: number = 0;

  // Shared playback state
  sourceVersion: number = 0;
  audioFilter: string = '';
  lavfiComplex: string = '';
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
  lastStateKey: string = '';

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
  private eventSink: EventSink | null = null;
  private sessions: Map<number, OhosPlayerSession> = new Map<number, OhosPlayerSession>();
  private nextSessionId: number = 1;
  private tickerId: number = -1;
  private nativeMpvAvailable: boolean = true;
  private hevcDecoderUnsupported: boolean = false;

  getUniqueClassName(): string {
    return 'BiliPlayerPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.appContext = binding.getApplicationContext();
    this.textureRegistry = binding.getTextureRegistry();
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/player');
    this.methodChannel.setMethodCallHandler(this);
    this.eventChannel = new EventChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/player/events');
    this.eventChannel.setStreamHandler(new PlayerEventStreamHandler((sink: EventSink | null): void => {
      this.eventSink = sink;
    }));
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.stopTicker();
    this.methodChannel?.setMethodCallHandler(null);
    this.eventChannel?.setStreamHandler(null);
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
      result.success(this.probeCodecCapabilities(width, height, frameRate));
      return;
    }

    if (method === 'create') {
      const registry: TextureRegistry | null = this.textureRegistry;
      if (registry === null) {
        result.error('NO_REGISTRY', 'TextureRegistry unavailable', null);
        return;
      }
      const diagnostics: boolean = this.readBool(call.argument('diagnostics'), false);
      const textureId: number = registry.getTextureId();
      const entry: SurfaceTextureEntry = registry.registerTexture(textureId);
      try {
        registry.setTextureBufferSize(textureId, DEFAULT_SURFACE_WIDTH, DEFAULT_SURFACE_HEIGHT);
      } catch (_) {}
      const sid: number = this.nextSessionId++;
      const session: OhosPlayerSession = new OhosPlayerSession(sid, textureId, entry, diagnostics);
      this.sessions.set(sid, session);
      this.ensureTicker();

      const initPromise: Promise<void> = this.initMpvForSession(session);
      session.mpvInitPromise = initPromise;
      initPromise.then((): void => {
        if (session.mpvInitPromise === initPromise) {
          session.mpvInitPromise = null;
        }
        if (session.released) {
          result.error('RELEASED', 'Session released during create', null);
          return;
        }
        const payload: Record<string, Object> = {
          'sessionId': sid,
          'textureId': textureId,
        };
        result.success(payload);
      }).catch((): void => {
        if (session.mpvInitPromise === initPromise) {
          session.mpvInitPromise = null;
        }
        if (session.released) {
          result.error('RELEASED', 'Session released during create', null);
          return;
        }
        // Fallback cleanly to AVPlayer when libbilimpv initialization fails.
        session.useMpv = false;
        const payload: Record<string, Object> = {
          'sessionId': sid,
          'textureId': textureId,
        };
        result.success(payload);
      });
      return;
    }

    const sid: number = this.readNumber(call.argument('sessionId'), 0);
    const session: OhosPlayerSession | undefined = this.sessions.get(sid);

    if (method === 'release') {
      this.releaseSession(sid).then((): void => {
        result.success(null);
      }).catch((): void => {
        result.success(null);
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
        this.applySurfaceSize(session, width, height);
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
      const autoPlay: boolean = method === 'reload' ? true : this.readBool(call.argument('autoPlay'), true);
      const videoCandidates: Array<string> = this.mergeCandidates(videoUrl, videoBackups);
      const audioCandidates: Array<string> = this.mergeCandidates(audioUrl, audioBackups);
      this.openMedia(session, videoCandidates, audioCandidates, headers, proxy, startSec, sourceVersion, autoPlay)
        .then((): void => result.success(null))
        .catch((err: Object): void => {
          this.emitDiscrete(session, 'error', -2, String(err));
          result.success(null);
        });
      return;
    }

    if (method === 'play') {
      session.eof = false;
      session.paused = false;
      session.autoPlay = true;
      if (session.useMpv && session.mpvHandle > 0) {
        if (session.loaded) {
          session.mpvAutoPlayDispatched = true;
          try {
            bilimpv.play(session.mpvHandle);
          } catch (_) {}
        } else if (session.mpvLoadFailed && session.videoCandidates.length > 0) {
          session.mpvLoadFailed = false;
          const retrySec: number = session.positionMs > 100 ? session.positionMs / 1000 : 0;
          this.openMediaMpv(session, session.sourceVersion, retrySec).catch((): void => {});
        }
      } else {
        this.playPlayers(session);
      }
      this.emitState(session);
      result.success(null);
      return;
    }

    if (method === 'pause') {
      session.paused = true;
      session.autoPlay = false;
      if (session.useMpv && session.mpvHandle > 0) {
        try {
          bilimpv.pause(session.mpvHandle);
        } catch (_) {}
      } else {
        this.pausePlayers(session);
      }
      this.emitState(session);
      result.success(null);
      return;
    }

    if (method === 'seek') {
      const sec: number = Math.max(0, this.readNumber(call.argument('seconds'), 0));
      const reqId: number = Math.max(0, Math.round(this.readNumber(call.argument('requestId'), 0)));
      const precise: boolean = this.readBool(call.argument('precise'), true);
      const ms: number = Math.round(sec * 1000);
      session.positionMs = ms;
      session.audioPositionMs = ms;
      session.eof = false;
      if (session.useMpv && session.mpvHandle > 0 && session.mpvOpened && session.loaded) {
        session.pendingSeekRequestId = reqId;
        session.pendingSeekTargetMs = ms;
        session.pendingSeekAtMs = Date.now();
        try {
          bilimpv.seek(session.mpvHandle, sec, reqId, precise);
        } catch (_) {
          session.pendingSeekRequestId = 0;
          this.emitDiscrete(session, 'seekDone', 0, '', reqId, sec);
        }
      } else if (!session.loaded) {
        session.pendingStartMs = ms;
        if (session.useMpv && session.mpvHandle > 0 && session.mpvOpened) {
          session.pendingSeekRequestId = reqId;
          session.pendingSeekTargetMs = ms;
          session.pendingSeekAtMs = Date.now();
          try {
            bilimpv.seek(session.mpvHandle, sec, reqId, precise);
          } catch (_) {
            session.pendingSeekRequestId = 0;
          }
        }
      } else {
        this.seekPlayerSafe(session.videoPlayer, ms);
        this.seekPlayerSafe(session.audioPlayer, ms);
        this.emitDiscrete(session, 'seekDone', 0, '', reqId, sec);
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
        } catch (_) {}
      } else {
        const speedEnum: media.PlaybackSpeed = this.mapSpeed(rate);
        this.setSpeedSafe(session.videoPlayer, speedEnum);
        this.setSpeedSafe(session.audioPlayer, speedEnum);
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
        } catch (_) {}
      } else if (session.audioPlayer !== null) {
        this.setVolumeSafe(session.audioPlayer, vol);
      } else {
        this.setVolumeSafe(session.videoPlayer, vol);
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
        } catch (_) {}
      }
      result.success(null);
      return;
    }

    if (method === 'setVideoRotation') {
      const deg: number = Math.round(this.readNumber(call.argument('degrees'), 0));
      const normalized: number = ((deg % 360) + 360) % 360;
      const snapped: number = Math.round(normalized / 90) * 90 % 360;
      session.rotation = snapped;
      // Flutter's BiliVideoPlayerView applies RotatedBox(quarterTurns) around Texture(textureId),
      // so do not double-rotate inside mpv's GL output; echo normalized rotation in state.
      result.success(null);
      return;
    }

    if (method === 'setProperty') {
      const name: string = this.readString(call.argument('name')).trim();
      const value: string = this.readString(call.argument('value'));
      if (name === 'af') {
        session.audioFilter = value;
      } else if (name === 'lavfi-complex') {
        session.lavfiComplex = value;
      }
      if ((name === 'af' || name === 'lavfi-complex') && session.useMpv && session.mpvHandle > 0) {
        try {
          if (typeof bilimpv.setProperty === 'function') {
            bilimpv.setProperty(session.mpvHandle, name, value);
          }
        } catch (_) {}
      }
      result.success(null);
      return;
    }

    if (method === 'captureFrame') {
      this.captureSurfaceFrame(session).then((bytes: Uint8Array | null): void => {
        result.success(bytes);
      }).catch((): void => {
        result.success(null);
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
        const existing: fs.Stat = fs.statSync(targetPath);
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
        let file: fs.File;
        try {
          file = await fs.open(
            targetPath,
            fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE,
          );
        } catch (openErr) {
          throw openErr instanceof Error ? openErr : new Error(String(openErr));
        }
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
        } catch (writeErr) {
          throw writeErr instanceof Error ? writeErr : new Error(String(writeErr));
        } finally {
          try {
            await fs.close(file);
          } catch (_) {}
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
        if (fs.accessSync(candidate)) {
          return candidate;
        }
      } catch (_) {}
    }
    throw new Error('TLS CA bundle unavailable');
  }

  private async initMpvForSession(session: OhosPlayerSession): Promise<void> {
    if (!this.isMpvModuleReady() || session.released) {
      session.useMpv = false;
      return;
    }
    try {
      const caFile: string = await this.ensureCaFile();
      if (session.released) return;
      const emulatorCompat: boolean = this.isEmulatorOrUnverifiedDevice();
      // Keep diagnostics disabled by default to avoid 16 per-frame mpv property
      // observers waking the native loop; hwdec & cache duration are in core props.
      const handle: number = await bilimpv.create(session.surfaceId, caFile, false, emulatorCompat);
      if (session.released) {
        try {
          await bilimpv.release(handle);
        } catch (_) {}
        return;
      }
      session.mpvHandle = handle;
      session.useMpv = true;
      session.mpvOpened = false;
      session.mpvFailedOutput = false;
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
    let maxLong: number = 1920;
    let maxShort: number = 1080;
    try {
      const d: display.Display = display.getDefaultDisplaySync();
      if (d.width > 0 && d.height > 0) {
        maxLong = Math.max(1280, Math.min(2560, Math.max(d.width, d.height)));
        maxShort = Math.max(720, Math.min(1440, Math.min(d.width, d.height)));
      }
    } catch (_) {}
    const isLandscapeVideo: boolean = targetW >= targetH;
    const capW: number = isLandscapeVideo ? maxLong : maxShort;
    const capH: number = isLandscapeVideo ? maxShort : maxLong;
    if (targetW > capW || targetH > capH) {
      const scale: number = Math.min(capW / targetW, capH / targetH);
      targetW = Math.max(2, Math.round(targetW * scale));
      targetH = Math.max(2, Math.round(targetH * scale));
    }
    return this.applySurfaceSize(session, targetW, targetH);
  }

  private async openMedia(
    session: OhosPlayerSession,
    videoCandidates: Array<string>,
    audioCandidates: Array<string>,
    headers: Record<string, string>,
    proxy: string,
    startSeconds: number,
    sourceVersion: number,
    autoPlay: boolean,
  ): Promise<void> {
    if (session.mpvInitPromise !== null) {
      try {
        await session.mpvInitPromise;
      } catch (_) {}
    }
    if (session.released) return;

    session.sourceVersion = sourceVersion;
    session.videoCandidates = videoCandidates;
    session.audioCandidates = audioCandidates;
    session.videoCandidateIndex = 0;
    session.audioCandidateIndex = 0;
    session.headers = headers;
    session.proxy = proxy;
    session.autoPlay = autoPlay;
    session.paused = !autoPlay;
    session.pendingStartMs = startSeconds > 0.1 ? Math.round(startSeconds * 1000) : 0;

    if (session.videoCandidates.length === 0) {
      if (!session.useMpv) {
        await this.disposePlayers(session);
      }
      this.emitDiscrete(session, 'error', -1, '播放地址为空');
      return;
    }

    if (session.useMpv) {
      const ok: boolean = await this.openMediaMpv(session, sourceVersion, startSeconds);
      if (ok || session.released || session.sourceVersion !== sourceVersion) {
        return;
      }
      // Fall back to AVPlayer if native libbilimpv failed to initialize/open.
      await this.fallbackSessionToAvPlayer(session, 'bilimpv open failed');
      return;
    }

    await this.prepareCurrentCandidate(session, sourceVersion);
  }

  private async openMediaMpv(
    session: OhosPlayerSession,
    sourceVersion: number,
    startSeconds: number,
  ): Promise<boolean> {
    // Serialize open/reload operations per session so concurrent opens cannot
    // race bilimpv.open or leak native handles.
    while (session.mpvOpenPromise !== null) {
      try {
        await session.mpvOpenPromise;
      } catch (_) {}
      if (session.released || session.sourceVersion !== sourceVersion) return true;
    }
    let ok: boolean = true;
    const runPromise: Promise<void> = (async (): Promise<void> => {
      ok = await this.openMediaMpvSerialized(session, sourceVersion, startSeconds);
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
    sourceVersion: number,
    startSeconds: number,
  ): Promise<boolean> {
    if (session.mpvHandle === 0 || session.mpvFailedOutput) {
      await this.releaseMpvHandle(session);
      if (session.released || session.sourceVersion !== sourceVersion) return true;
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
    if (session.released || session.sourceVersion !== sourceVersion) return true;

    const primaryVideo: string = this.normalizeMpvUrl(session.videoCandidates[0] ?? '');
    const primaryAudio: string = session.audioCandidates.length > 0
      ? this.normalizeMpvUrl(session.audioCandidates[0])
      : '';
    if (primaryVideo.length === 0) {
      this.emitDiscrete(session, 'error', -1, '播放地址为空');
      return true;
    }

    const videoBackups: Array<string> = [];
    for (let i: number = 1; i < session.videoCandidates.length && videoBackups.length < 8; i++) {
      const u: string = this.normalizeMpvUrl(session.videoCandidates[i]);
      if (u.length > 0) videoBackups.push(u);
    }
    const audioBackups: Array<string> = [];
    for (let i: number = 1; i < session.audioCandidates.length && audioBackups.length < 8; i++) {
      const u: string = this.normalizeMpvUrl(session.audioCandidates[i]);
      if (u.length > 0) audioBackups.push(u);
    }

    const normalizedHeaders: Record<string, string> = this.normalizeHeaders(primaryVideo, session.headers);
    const headerLines: Array<string> = this.formatMpvHeaders(normalizedHeaders);
    const safeProxy: string = this.sanitizeProxy(session.proxy);
    const safeStart: number = Number.isFinite(startSeconds) && startSeconds > 0.1 ? startSeconds : 0;

    session.loaded = false;
    session.eof = false;
    session.buffering = true;
    session.width = 0;
    session.height = 0;
    session.durationMs = 0;
    session.lastStateKey = '';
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
    session.pendingSeekRequestId = 0;
    session.positionMs = session.pendingStartMs;
    session.bufferedMs = 0;

    const handle: number = session.mpvHandle;
    try {
      // Apply audioOnly and audio filter options before opening so FILE_LOADED sees the right mode.
      try { bilimpv.audioOnly(handle, session.audioOnly); } catch (_) {}
      if (typeof bilimpv.setProperty === 'function') {
        try { bilimpv.setProperty(handle, 'lavfi-complex', session.lavfiComplex); } catch (_) {}
        try { bilimpv.setProperty(handle, 'af', session.audioFilter); } catch (_) {}
      }
      if (!session.mpvOpened) {
        if (safeStart > 0) {
          await bilimpv.open(
            handle,
            primaryVideo,
            primaryAudio,
            headerLines,
            safeProxy,
            videoBackups,
            audioBackups,
            safeStart,
          );
        } else {
          await bilimpv.open(
            handle,
            primaryVideo,
            primaryAudio,
            headerLines,
            safeProxy,
            videoBackups,
            audioBackups,
          );
        }
        // OpenNative succeeded in C++: mark opened unconditionally before any
        // sourceVersion bailout so superseding calls use bilimpv.reload.
        session.mpvOpened = true;
        if (session.released || session.sourceVersion !== sourceVersion) return true;
        session.mpvExpectedSourceVersion = 0;
      } else {
        const reloadVersion: number = ++session.mpvReloadSeq;
        bilimpv.reload(
          handle,
          primaryVideo,
          primaryAudio,
          headerLines,
          safeStart,
          reloadVersion,
          videoBackups,
          audioBackups,
        );
        session.mpvExpectedSourceVersion = reloadVersion;
      }

      if (session.rate !== 1.0) {
        try { bilimpv.rate(handle, session.rate); } catch (_) {}
      }
      if (session.volume !== 1.0) {
        try { bilimpv.volume(handle, session.volume); } catch (_) {}
      }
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
    session.paused = !session.autoPlay;
    await this.releaseMpvHandle(session);
    if (session.released || session.sourceVersion !== version) return;
    await this.prepareCurrentCandidate(session, version);
  }

  private pollMpvSession(session: OhosPlayerSession): void {
    const handle: number = session.mpvHandle;
    if (handle <= 0 || session.released || session.mpvFailedOutput) return;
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
      session.pendingSeekRequestId > 0 && nowMs - session.pendingSeekAtMs < 2500;
    if (session.pendingSeekRequestId > 0 && !seekInFlight) {
      session.pendingSeekRequestId = 0;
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
    session.cacheSpeed = Number.isFinite(state.cacheSpeed) && state.cacheSpeed > 0
      ? Math.round(state.cacheSpeed)
      : 0;
    session.buffering = state.buffering;
    session.preloaded = state.preloaded;
    session.droppedFrames = Number.isFinite(state.droppedFrames) && state.droppedFrames > 0
      ? Math.round(state.droppedFrames)
      : 0;
    const fps: number = Number.isFinite(state.videoFps) && state.videoFps > 0
      ? state.videoFps
      : (Number.isFinite(state.estimatedVideoFps) && state.estimatedVideoFps > 0 ? state.estimatedVideoFps : 0);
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
      }
    }

    const events: Array<MpvEvent> = state.events ?? [];
    for (let i: number = 0; i < events.length; i++) {
      if (session.released || !session.useMpv) return;
      const ev: MpvEvent = events[i];
      if (ev.kind === 'file-loaded') {
        this.onMpvLoaded(session);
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
          if (reqId >= session.pendingSeekRequestId) {
            session.pendingSeekRequestId = 0;
          }
          const landingPos: number = Number.isFinite(ev.position) && ev.position >= 0
            ? ev.position
            : session.positionMs / 1000;
          session.positionMs = Math.round(landingPos * 1000);
          this.emitDiscrete(session, 'seekDone', 0, '', reqId, landingPos);
        }
      } else if (ev.kind === 'playing') {
        session.paused = false;
        session.mpvPlayObserved = true;
      } else if (ev.kind === 'paused') {
        if (!session.autoPlay || session.mpvPlayObserved) {
          session.paused = true;
        }
      } else if (ev.kind === 'audio-mode') {
        session.audioOnly = ev.request === 1;
      } else if (ev.kind === 'end-file') {
        if (ev.errorCode < 0) {
          if (this.handleMpvError(session, ev.errorCode, '播放内核读取媒体结束失败')) {
            return;
          }
        } else if (!session.eof) {
          session.eof = true;
          session.paused = true;
          this.emitDiscrete(session, 'eof');
        }
      } else if (ev.kind === 'audio-error' || ev.kind === 'error') {
        const isAudioError: boolean = ev.kind === 'audio-error';
        if (isAudioError || !session.loaded) {
          session.mpvLoadFailed = true;
          session.loaded = false;
          session.paused = true;
          session.buffering = false;
          this.emitState(session);
        }
        const msg: string = isAudioError ? '音轨加载失败' : '播放内核无法读取当前线路';
        if (this.handleMpvError(session, ev.errorCode, msg)) {
          return;
        }
      }
    }

    if (session.released || !session.useMpv) return;

    if (!session.loaded && state.loaded) {
      this.onMpvLoaded(session);
    }

    if (session.loaded && !session.eof && state.eof) {
      session.eof = true;
      session.paused = true;
      this.emitDiscrete(session, 'eof');
    } else if (!state.eof) {
      session.eof = false;
    }

    if (session.loaded && (session.mpvPlayObserved || !session.autoPlay)) {
      session.paused = state.paused;
    }

    this.maybeEmitMpvFirstFrame(session, state);
    this.emitState(session);
  }

  private maybeEmitMpvFirstFrame(session: OhosPlayerSession, state: MpvState): void {
    if (session.firstFrameEmitted || !session.mpvPlaybackRestartSeen) return;
    const isAudioOnlyStream: boolean = session.audioOnly || (state.loaded && !state.videoSelected);
    if (!isAudioOnlyStream && (session.width <= 0 || session.height <= 0)) return;
    const now: number = Date.now();
    if (!isAudioOnlyStream && session.awaitingResizeForFirstFrame) {
      const resizeSettled: boolean =
        (session.resizeAckedAtMs > 0 && now - session.resizeAckedAtMs >= 50) ||
        (session.resizeRequestedAtMs > 0 && now - session.resizeRequestedAtMs >= 300);
      if (!resizeSettled) return;
    } else if (!isAudioOnlyStream && session.hadPreviousMedia) {
      if (now - session.mpvPlaybackRestartAtMs < 60) return;
    }
    session.firstFrameEmitted = true;
    session.awaitingResizeForFirstFrame = false;
    this.stopStartupPoll(session);
    this.emitDiscrete(session, 'firstFrame');
  }

  private startStartupPoll(session: OhosPlayerSession): void {
    this.stopStartupPoll(session);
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

  private onMpvLoaded(session: OhosPlayerSession): void {
    if (session.loaded) return;
    session.loaded = true;
    session.mpvLoadFailed = false;
    session.buffering = false;
    this.emitDiscrete(session, 'ready');
    if (session.autoPlay && !session.paused && !session.mpvAutoPlayDispatched && session.mpvHandle > 0) {
      session.mpvAutoPlayDispatched = true;
      try {
        bilimpv.play(session.mpvHandle);
      } catch (_) {}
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
    session.mpvOpened = false;
    session.mpvAutoPlayDispatched = false;
    session.mpvPlayObserved = false;
    session.mpvLoadFailed = false;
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
    await this.disposePlayers(session);
    if (session.released || session.sourceVersion !== sourceVersion) return;

    session.loaded = false;
    session.eof = false;
    session.buffering = true;
    session.width = 0;
    session.height = 0;
    session.lastStateKey = '';
    session.videoPrepared = false;
    session.audioPrepared = false;
    session.firstFrameEmitted = false;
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

    if (audioUrl.length > 0) {
      const ap: media.AVPlayer = await media.createAVPlayer();
      if (session.released || session.sourceVersion !== sourceVersion) {
        try { await ap.release(); } catch (_) {}
        return;
      }
      session.audioPlayer = ap;
      this.bindAudioPlayer(session, ap, audioUrl, session.headers, sourceVersion);
    }

    this.bindVideoPlayer(session, vp, sourceVersion);
    await this.assignSource(session, vp, videoUrl, session.headers);
    this.emitState(session);
  }

  private tryBackupCandidate(session: OhosPlayerSession, sourceVersion: number): boolean {
    if (session.released || session.sourceVersion !== sourceVersion) return false;
    const hasNextVideo: boolean = session.videoCandidateIndex + 1 < session.videoCandidates.length;
    const hasNextAudio: boolean = session.audioCandidateIndex + 1 < session.audioCandidates.length;
    if (!hasNextVideo && !hasNextAudio) return false;
    if (hasNextVideo) session.videoCandidateIndex++;
    if (hasNextAudio) session.audioCandidateIndex++;
    if (session.positionMs > 0) {
      session.pendingStartMs = session.positionMs;
    }
    this.prepareCurrentCandidate(session, sourceVersion).catch((err: Object): void => {
      if (!session.released && session.sourceVersion === sourceVersion) {
        this.emitDiscrete(session, 'error', -4, String(err));
      }
    });
    return true;
  }

  private bindVideoPlayer(
    session: OhosPlayerSession,
    vp: media.AVPlayer,
    sourceVersion: number,
  ): void {
    vp.on('stateChange', (state: string): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      if (state === 'initialized') {
        vp.surfaceId = session.surfaceId;
        vp.prepare().catch((err: Object): void => {
          if (session.released || session.sourceVersion !== sourceVersion) return;
          const errRec: Record<string, Object> = err as Record<string, Object>;
          const code: number = this.readNumber(errRec['code'], -3);
          const rawMsg: string = this.readString(errRec['message']);
          const msg: string = rawMsg.length > 0 ? rawMsg : String(err);
          if (this.isUnsupportedCodecError(code, msg)) {
            this.emitDiscrete(session, 'error', code, this.normalizeCodecErrorMessage(code, msg));
            return;
          }
          if (!this.tryBackupCandidate(session, sourceVersion)) {
            this.emitDiscrete(session, 'error', code, msg);
          }
        });
      } else if (state === 'prepared') {
        session.videoPrepared = true;
        session.loaded = true;
        session.buffering = false;
        session.durationMs = vp.duration > 0 ? vp.duration : 0;
        session.width = vp.width > 0 ? vp.width : session.width;
        session.height = vp.height > 0 ? vp.height : session.height;
        if (session.width > 0 && session.height > 0) {
          this.syncSurfaceToVideoDimensions(session, session.width, session.height);
        }
        try {
          vp.videoScaleType = media.VideoScaleType.VIDEO_SCALE_TYPE_FIT;
        } catch (_) {}
        this.setVolumeSafe(vp, session.audioPlayer !== null ? 0 : session.volume);
        if (session.rate !== 1.0) {
          this.setSpeedSafe(vp, this.mapSpeed(session.rate));
        }
        if (session.pendingStartMs > 0) {
          this.seekPlayerSafe(vp, session.pendingStartMs);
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
        session.buffering = false;
        this.emitState(session);
      } else if (state === 'paused') {
        session.paused = true;
        this.emitState(session);
      } else if (state === 'completed') {
        session.eof = true;
        session.paused = true;
        this.pausePlayerSafe(session.audioPlayer);
        this.emitDiscrete(session, 'eof');
      }
    });

    vp.on('startRenderFrame', (): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      session.buffering = false;
      if (!session.firstFrameEmitted) {
        session.firstFrameEmitted = true;
        this.emitDiscrete(session, 'firstFrame');
      }
      this.emitState(session);
    });

    vp.on('timeUpdate', (ms: number): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      session.positionMs = ms >= 0 ? ms : 0;
      const ap: media.AVPlayer | null = session.audioPlayer;
      if (ap !== null && session.audioPrepared && !session.paused && ap.state === 'playing') {
        const drift: number = Math.abs(session.positionMs - session.audioPositionMs);
        const now: number = Date.now();
        if (drift > 450 && now - session.lastAudioSyncAtMs > 2000) {
          session.lastAudioSyncAtMs = now;
          this.seekPlayerSafe(ap, session.positionMs);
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
        this.pausePlayerSafe(session.audioPlayer);
      } else if (infoType === media.BufferingInfoType.BUFFERING_END) {
        session.buffering = false;
        if (!session.paused && session.audioPrepared) {
          this.playPlayerSafe(session.audioPlayer);
        }
      } else if (infoType === media.BufferingInfoType.CACHED_DURATION && value >= 0) {
        session.bufferedMs = session.positionMs + value;
      }
    });

    vp.on('error', (err): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.videoPlayer !== vp) return;
      const code: number = err.code ?? -4;
      if (code === 801 || code === 5400102) return;
      const rawMsg: string = err.message ?? 'AVPlayer error';
      if (this.isUnsupportedCodecError(code, rawMsg)) {
        this.emitDiscrete(
          session,
          'error',
          code,
          this.normalizeCodecErrorMessage(code, rawMsg),
        );
        return;
      }
      if (this.tryBackupCandidate(session, sourceVersion)) return;
      this.emitDiscrete(session, 'error', code, rawMsg);
    });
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
      if (state === 'initialized') {
        ap.prepare().catch((): void => {});
      } else if (state === 'prepared') {
        session.audioPrepared = true;
        this.clearAudioWaitTimer(session);
        this.setVolumeSafe(ap, session.volume);
        if (session.rate !== 1.0) {
          this.setSpeedSafe(ap, this.mapSpeed(session.rate));
        }
        const targetMs: number = Math.max(session.pendingStartMs, session.positionMs);
        if (targetMs > 150) {
          this.seekPlayerSafe(ap, targetMs);
          session.audioPositionMs = targetMs;
        }
        if (!session.paused && session.videoPrepared) {
          this.playPlayers(session);
        }
      }
    });

    ap.on('timeUpdate', (ms: number): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.audioPlayer !== ap) return;
      session.audioPositionMs = ms >= 0 ? ms : 0;
    });

    ap.on('error', (err): void => {
      if (session.released || session.sourceVersion !== sourceVersion || session.audioPlayer !== ap) return;
      const code: number = err.code ?? -5;
      if (code === 801 || code === 5400102) return;
      this.clearAudioWaitTimer(session);
      if (session.audioCandidateIndex + 1 < session.audioCandidates.length) {
        this.tryBackupCandidate(session, sourceVersion);
        return;
      }
      if (!session.paused && session.videoPrepared) {
        this.playPlayerSafe(session.videoPlayer);
      }
    });

    this.assignSource(session, ap, audioUrl, headers).catch((): void => {});
  }

  private async assignSource(
    session: OhosPlayerSession,
    player: media.AVPlayer,
    url: string,
    headers: Record<string, string>,
  ): Promise<void> {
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
      const file: fs.File = fs.openSync(cleanPath, fs.OpenMode.READ_ONLY);
      session.openFds.push(file.fd);
      player.url = 'fd://' + String(file.fd);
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

  private playPlayerSafe(player: media.AVPlayer | null): void {
    if (player === null) return;
    const st: string = player.state;
    if (st === 'prepared' || st === 'paused' || st === 'completed') {
      try {
        player.play().catch((): void => {});
      } catch (_) {}
    }
  }

  private pausePlayerSafe(player: media.AVPlayer | null): void {
    if (player === null) return;
    if (player.state === 'playing') {
      try {
        player.pause().catch((): void => {});
      } catch (_) {}
    }
  }

  private seekPlayerSafe(player: media.AVPlayer | null, ms: number): void {
    if (player === null) return;
    if (this.isOperableState(player.state)) {
      try {
        player.seek(ms, media.SeekMode.SEEK_CLOSEST);
      } catch (_) {}
    }
  }

  private setSpeedSafe(player: media.AVPlayer | null, speed: media.PlaybackSpeed): void {
    if (player === null) return;
    if (this.isOperableState(player.state)) {
      try {
        player.setSpeed(speed);
      } catch (_) {}
    }
  }

  private setVolumeSafe(player: media.AVPlayer | null, volume: number): void {
    if (player === null) return;
    if (this.isOperableState(player.state)) {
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
    this.playPlayerSafe(session.videoPlayer);
    if (session.audioPrepared) {
      this.playPlayerSafe(session.audioPlayer);
    }
  }

  private pausePlayers(session: OhosPlayerSession): void {
    this.clearAudioWaitTimer(session);
    this.pausePlayerSafe(session.videoPlayer);
    this.pausePlayerSafe(session.audioPlayer);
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

  private async disposePlayers(session: OhosPlayerSession): Promise<void> {
    this.clearAudioWaitTimer(session);
    const vp: media.AVPlayer | null = session.videoPlayer;
    const ap: media.AVPlayer | null = session.audioPlayer;
    session.videoPlayer = null;
    session.audioPlayer = null;
    session.videoPrepared = false;
    session.audioPrepared = false;
    if (vp !== null) {
      try { await vp.release(); } catch (_) {}
    }
    if (ap !== null) {
      try { await ap.release(); } catch (_) {}
    }
    const fds: Array<number> = session.openFds.splice(0, session.openFds.length);
    for (let i: number = 0; i < fds.length; i++) {
      try { fs.closeSync(fds[i]); } catch (_) {}
    }
  }

  private async releaseSession(sid: number): Promise<void> {
    const session: OhosPlayerSession | undefined = this.sessions.get(sid);
    if (session === undefined) return;
    this.sessions.delete(sid);
    session.released = true;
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
      this.textureRegistry?.unregisterTexture(session.textureId);
    } catch (_) {}
    if (this.sessions.size === 0) {
      this.stopTicker();
    }
  }

  private ensureTicker(): void {
    if (this.tickerId >= 0) return;
    this.tickerId = setInterval((): void => {
      this.sessions.forEach((session: OhosPlayerSession): void => {
        if (session.released) return;
        if (session.useMpv && session.mpvHandle > 0 && session.mpvOpened && !session.mpvFailedOutput) {
          this.pollMpvSession(session);
        } else if (!session.paused || session.buffering) {
          this.emitState(session);
        }
      });
    }, 250);
  }

  private stopTicker(): void {
    if (this.tickerId >= 0) {
      clearInterval(this.tickerId);
      this.tickerId = -1;
    }
  }

  private emitState(session: OhosPlayerSession): void {
    if (this.eventSink === null) return;
    const hwdecVal: string = session.hwdec.length > 0 ? session.hwdec : (session.useMpv ? 'libmpv' : 'ohos_avplayer');
    const bufferedMs: number = Math.max(session.positionMs, session.bufferedMs);
    const stateKey: string = `${session.sourceVersion}|${session.positionMs}|${session.durationMs}|${bufferedMs}|${session.width}x${session.height}|${session.rotation}|${session.paused ? 1 : 0}|${session.buffering ? 1 : 0}|${session.eof ? 1 : 0}|${session.loaded ? 1 : 0}|${session.rate}|${hwdecVal}`;
    if (stateKey === session.lastStateKey) return;
    session.lastStateKey = stateKey;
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
      'buffering': session.buffering,
      'eof': session.eof,
      'loaded': session.loaded,
      'preloaded': session.preloaded,
      'speed': session.rate,
      'hwdec': hwdecVal,
      'droppedFrames': session.droppedFrames,
      'videoFps': session.videoFps,
    };
    this.eventSink.success(payload);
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
    this.eventSink.success(payload);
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
