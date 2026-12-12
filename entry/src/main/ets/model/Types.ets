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
  smb?: SmbServer;
  enabled: boolean;
  createdAt: number;
  lastScanAt: number;
  baselineDone: boolean;
  baselineAt?: number;
}
