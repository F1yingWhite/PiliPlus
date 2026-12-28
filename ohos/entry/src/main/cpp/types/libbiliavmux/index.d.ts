export interface NativeDashMuxResult {
  bytes: number;
  videoSamples: number;
  audioSamples: number;
  /** System MP4 timing limits; diagnostics, not a product success message. */
  details: string;
}

export interface NativeDashMuxJob {
  id: string;
  /** Resolves only after Stop, fsync, verification and all native/FD cleanup. */
  completion: Promise<NativeDashMuxResult>;
}

/** Read-only single AVC/AAC-LC MP4 inputs; an exclusively created local output. */
export const start: (videoPath: string, audioPath: string, outputPath: string) => NativeDashMuxJob;
/** Cooperative flag only; await the job completion before removing owned files. */
export const cancel: (id: string) => void;
/** Scans a complete MP4 for exactly one nonempty AVC and AAC-LC track. */
export const validate: (path: string) => Promise<NativeDashMuxResult>;
/** Cancelable read-only validation, using the same completion cleanup barrier. */
export const validateJob: (path: string) => NativeDashMuxJob;
