import { Source, SmbServer } from '../../model/Types';
import { AtomicJsonFile } from '../../utils/AtomicJsonFile';
import { sha1Hex } from '../../utils/Hash';

// Persisted list of user-configured media sources (local folders and SMB shares).
// IDs are content-derived so re-adding the same root yields the same source ID.
export class SourceStore {
  private sources: Source[] = [];
  private path: string;

  constructor(path: string) {
    this.path = path;
  }

  load(): void {
    this.sources = AtomicJsonFile.read<Source[]>(this.path, []);
  }

  save(): void {
    const slash = this.path.lastIndexOf('/');
    if (slash > 0) {
      AtomicJsonFile.ensureDir(this.path.substring(0, slash));
    }
    AtomicJsonFile.write(this.path, this.sources);
  }

  list(): Source[] {
    return this.sources.slice();
  }

  get(id: string): Source | undefined {
    return this.sources.find((s: Source) => s.id === id);
  }

  async addLocal(label: string, uri: string, mode?: number): Promise<Source> {
    const id = await sha1Hex(`local:${uri}`);
    const existing = this.get(id);
    if (existing !== undefined) {
      existing.localRootUri = uri;
      existing.localMode = mode;
      existing.label = label;
      existing.enabled = true;
      this.save();
      return existing;
    }
    const source: Source = {
      id: id,
      type: 'local',
      label: label,
      localRootUri: uri,
      localMode: mode,
      enabled: true,
      createdAt: Date.now(),
      lastScanAt: 0,
      baselineDone: false
    };
    this.sources.push(source);
    this.save();
    return source;
  }

  async addSmb(label: string, server: SmbServer): Promise<Source> {
    const domainSuffix = server.domain !== undefined && server.domain !== ''
      ? `@${server.domain}` : '';
    const id = await sha1Hex(
      `smb:${server.host}:${server.port}/${server.share}/${server.rootPath}${domainSuffix}`);
    const existing = this.get(id);
    if (existing !== undefined) {
      existing.smb = server;
      existing.label = label;
      existing.enabled = true;
      this.save();
      return existing;
    }
    const source: Source = {
      id: id,
      type: 'smb',
      label: label,
      smb: server,
      enabled: true,
      createdAt: Date.now(),
      lastScanAt: 0,
      baselineDone: false
    };
    this.sources.push(source);
    this.save();
    return source;
  }

  update(source: Source): void {
    const idx = this.sources.findIndex((s: Source) => s.id === source.id);
    if (idx >= 0) {
      this.sources[idx] = source;
      this.save();
    }
  }

  remove(id: string): void {
    this.sources = this.sources.filter((s: Source) => s.id !== id);
    this.save();
  }

  setEnabled(id: string, enabled: boolean): void {
    const source = this.get(id);
    if (source !== undefined) {
      source.enabled = enabled;
      this.save();
    }
  }

  rename(id: string, label: string): void {
    const source = this.get(id);
    if (source !== undefined && label !== '') {
      source.label = label;
      this.save();
    }
  }
}
