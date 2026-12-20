export type SourceType = 'local' | 'smb';

export interface SmbServer {
  host: string;
  port: number;
  share: string;
  rootPath: string;
  domain?: string;
}

export interface Source {
  id: string;
  type: SourceType;
  label: string;
  localRootUri?: string;
  localMode?: number;
  smb?: SmbServer;
  enabled: boolean;
  createdAt: number;
  lastScanAt: number;
  baselineDone: boolean;
  baselineAt?: number;
}

export interface MediaItem {
  sourceId: string;
  path: string;
  name: string;
  size: number;
  isDir: boolean;
  mtime?: number;
  playable: boolean;
  durationMs?: number;
  coverPath?: string;
}

export interface RecentEntry {
  key: string;
  sourceId: string;
  path: string;
  name: string;
  size: number;
  firstSeen: number;
  lastSeen: number;
  modified?: number;
  durationMs?: number;
  missing?: boolean;
  hidden?: boolean;
}

export interface CoverMeta {
  coverPath: string;
  coverTimeMs: number;
  origin: 'auto' | 'frame';
  updatedAt: number;
}

export interface ProgressRecord {
  positionMs: number;
  durationMs: number;
  updatedAt: number;
}

export interface HistoryEntry {
  sourceId: string;
  path: string;
  name: string;
  size: number;
  positionMs: number;
  durationMs: number;
  updatedAt: number;
}

export interface Chapter {
  startMs: number;
  title: string;
}

export interface ScanResult {
  entries: MediaItem[];
  truncated: boolean;
  timedOut?: boolean;
  // Number of directory listings that threw during the scan.
  listErrors?: number;
  // True when the root listing failed and no directory was listed at all;
  // callers must not treat such a result as a complete scan.
  failed?: boolean;
}
