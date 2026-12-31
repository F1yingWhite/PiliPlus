/** All media positions are seconds; seek request identifies the caller's original request. */
export interface MpvCodecCapabilities {
  ready: boolean;
  avc: boolean;
  hevc: boolean;
  av1: boolean;
  avcHardware: boolean;
  hevcHardware: boolean;
  av1Hardware: boolean;
}

/** Bundled decoder list intersected with actual OH hardware size/frame-rate support. */
export const codecCapabilities: (width?: number, height?: number, frameRate?: number) => MpvCodecCapabilities;
/** Non-blocking worker-thread variant of codecCapabilities. */
export const codecCapabilitiesAsync: (width?: number, height?: number, frameRate?: number) => Promise<MpvCodecCapabilities>;

export interface MpvEvent {
  kind: string;
  request: number;
  position: number;
  errorCode: number;
}

/** Values observed from libmpv, with no application-side clock extrapolation. */
export interface MpvState {
  sourceVersion: number;
  position: number;
  /** Observed audio-pts in seconds; -1 means currently unavailable. */
  audioPts: number;
  /** Atomic selected-track state; populated when diagnostics are enabled. */
  audioStatus?: string;
  audioSelected?: boolean;
  audioExternal?: boolean;
  audioDuration?: number;
  audioStartTime?: number;
  /** Expected end in the same rebased PTS coordinates as audioWrittenPts. */
  audioEndPts?: number;
  /** Last actual PCM frame end, retained by the core after audio EOF. */
  audioWrittenPts?: number;
  /** Selected moving video's own state; a surviving audio master is not its clock. */
  videoStatus?: string;
  videoSelected: boolean;
  videoDuration?: number;
  videoStartTime?: number;
  videoEndPts?: number;
  videoDisplayedPts?: number;
  /** An audio track is selected; wait for its actual clock before publishing playback progress. */
  hasAudio: boolean;
  /** True only after native track selection disabled video while keeping selected audio. */
  audioOnly: boolean;
  duration: number;
  width: number;
  height: number;
  videoRotation: number;
  paused: boolean;
  buffering: boolean;
  eof: boolean;
  loaded: boolean;
  preloaded: boolean;
  speed: number;
  volume?: number;
  hwdec: string;
  cacheDuration: number;
  cacheSpeed?: number;
  /** Source and renderer-target color observations; populated when diagnostics are enabled. */
  sourcePrimaries?: string;
  sourceTransfer?: string;
  sourceFormat?: string;
  targetPrimaries?: string;
  targetTransfer?: string;
  vo?: string;
  avSync?: number;
  droppedFrames?: number;
  decoderDroppedFrames?: number;
  /** Native observed Hz / media FPS; -1 means unavailable. Multiply video FPS by speed for playback demand. */
  displayFps?: number;
  estimatedDisplayFps?: number;
  videoFps: number;
  estimatedVideoFps?: number;
  displaySyncActive?: boolean;
  /** Native counters; -1 means unavailable. Cadence frame drops are not decoder failures. */
  voDelayedFrames?: number;
  mistimedFrames?: number;
  events: Array<MpvEvent>;
}

/** caFilePath is the app-private path of the pinned Mozilla CA bundle. TLS verification is always enabled. */
export const create: (surfaceId: string, caFilePath: string, diagnostics?: boolean,
  emulatorCompat?: boolean, shaderCacheDir?: string) => Promise<number>;
/** Independent paused/software video extraction; no audio track or audio output is selected. */
export const createExtractor: (surfaceId: string, caFilePath: string) => Promise<number>;
/** Opens real demuxers behind on_preloaded without any decoder, output or audio focus. */
export const createPreloader: (caFilePath: string, emulatorCompat?: boolean, shaderCacheDir?: string) => Promise<number>;
/** Single-owner takeover retains the open source and binds its first real Surface before decoding. */
export const adopt: (id: number, surfaceId: string, autoPlay?: boolean) => Promise<void>;
/** Registers (or clears when null) an env-level coalesced wake callback invoked with the session ID. */
export const setNotifyCallback: (callback: ((id: number) => void) | null) => void;
/** Header lines remain exact strings. An explicit http:// proxy applies to both tracks; omitted/empty preserves defaults. */
export const open: (id: number, videoUrl: string, audioUrl: string, headers: Array<string>, proxy?: string,
  videoBackups?: Array<string>, audioBackups?: Array<string>, startSeconds?: number,
  autoPlay?: boolean, cacheProfile?: string, exactStart?: boolean, shaderCacheDir?: string) => Promise<void>;
/** Replace media in the same native session, opening directly at the retained playback position. */
export const reload: (id: number, videoUrl: string, audioUrl: string, headers: Array<string>, seconds: number,
  sourceVersion: number, videoBackups?: Array<string>, audioBackups?: Array<string>, proxy?: string,
  autoPlay?: boolean, cacheProfile?: string, exactStart?: boolean, shaderCacheDir?: string) => void;
export const poll: (id: number) => MpvState;
export const play: (id: number) => void;
export const pause: (id: number) => void;
export const stop: (id: number) => void;
export const seek: (id: number, seconds: number, request: number, precise: boolean) => void;
export const rate: (id: number, value: number) => void;
export const volume: (id: number, value: number) => void;
/** Clockwise rotation in degrees added to the source's rotation metadata. */
export const videoRotation: (id: number, degrees: number) => void;
/** Sets an allowlisted string mpv property (`af`, `lavfi-complex`, `hwdec`). */
export const setProperty: (id: number, name: string, value: string) => void;
/** Disable/restore only video on the same native timeline; video-only files retain their video track. */
export const audioOnly: (id: number, enabled: boolean) => void;
export const resize: (id: number, width: number, height: number) => void;
/** Cancels ownership immediately; waits for native shutdown away from the UI thread. */
export const release: (id: number) => Promise<void>;
