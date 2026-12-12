export type ThumbSourceKind = 'local' | 'smb';

export class ThumbToken {
  cancelled: boolean = false;

  cancel(): void {
    this.cancelled = true;
  }
}

// Bounded concurrency for frame extraction: local sources can use two decoders,
// SMB stays at one because reads are serialized in the transport layer, and
// playback forces a single worker so video decode keeps priority.
export class ThumbPolicy {
  static readonly LOCAL_MAX: number = 2;
  static readonly SMB_MAX: number = 1;
  static readonly TOTAL_MAX: number = 2;

  static canStart(kind: ThumbSourceKind, activeTotal: number, activeLocal: number,
    activeSmb: number, playing: boolean): boolean {
    if (playing) {
      return activeTotal < 1;
    }
    if (activeTotal >= ThumbPolicy.TOTAL_MAX) {
      return false;
    }
    return kind === 'local'
      ? activeLocal < ThumbPolicy.LOCAL_MAX
      : activeSmb < ThumbPolicy.SMB_MAX;
  }
}
