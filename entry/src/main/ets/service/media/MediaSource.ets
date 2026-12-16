import { MediaItem } from '../../model/Types';

export enum TargetKind {
  FD = 'fd',
  HTTP = 'http'
}

export interface PlaybackTarget {
  kind: TargetKind;
  fd: number;
  url: string;
  sourceId: string;
  path: string;
  fileId: string;
}

export interface MediaSource {
  list(path: string): Promise<MediaItem[]>;
  listSubtitleFiles(dirPath: string): Promise<string[]>;
  stat(path: string): Promise<MediaItem>;
  sourceKind(): 'local' | 'smb';
  canWrite(): boolean;
  remove(path: string): Promise<void>;
  rename(path: string, newName: string): Promise<void>;
  openForPlayback(path: string): Promise<PlaybackTarget>;
  releasePlayback(target: PlaybackTarget): Promise<void>;
  openForFrame(path: string): Promise<PlaybackTarget>;
  releaseFrame(target: PlaybackTarget): Promise<void>;
  readRange(path: string, offset: number, length: number): Promise<ArrayBuffer>;
}

export function joinRelative(parent: string, name: string): string {
  if (parent === '') {
    return name;
  }
  if (parent.endsWith('/')) {
    return `${parent}${name}`;
  }
  return `${parent}/${name}`;
}
