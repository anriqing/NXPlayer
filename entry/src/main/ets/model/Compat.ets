export type ContainerKind =
  'mp4' | 'mov' | 'mkv' | 'webm' | 'ts' | 'avi' | 'rmvb' | 'wmv' | 'flv' | 'unknown';

export type CompatVerdict = 'playable' | 'warning' | 'blocked' | 'unknown';

export interface ProbeResult {
  container: ContainerKind;
  videoCodecs: string[];
  audioCodecs: string[];
}

export interface CompatDecision {
  verdict: CompatVerdict;
  reason: string;
  probe?: ProbeResult;
  pluginAvailable: boolean;
}

export interface CompatRecord {
  key: string;
  size: number;
  mtime: number;
  verdict: CompatVerdict;
  reason: string;
  container: ContainerKind;
  videoCodecs: string;
  audioCodecs: string;
  updatedAt: number;
  version?: number;
}
