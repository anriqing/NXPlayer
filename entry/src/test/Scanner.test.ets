import { describe, it, expect } from '@ohos/hypium';
import { scanAll, ScanSource, ScanToken, EXCLUDED_DIRS } from '../main/ets/service/library/RecentAddedScanner';
import { MediaItem } from '../main/ets/model/Types';
import { Limits } from '../main/ets/common/Constants';

function file(path: string, name: string, size: number): MediaItem {
  return { sourceId: 's', path: path, name: name, size: size, isDir: false, playable: true };
}

function folder(path: string, name: string): MediaItem {
  return { sourceId: 's', path: path, name: name, size: 0, isDir: true, playable: false };
}

class FakeSource implements ScanSource {
  private tree: Map<string, MediaItem[]> = new Map();

  constructor() {
    this.tree.set('', [
      folder('A', 'A'),
      folder('@eaDir', '@eaDir'),
      file('root.mkv', 'root.mkv', 1),
      file('note.txt', 'note.txt', 1)
    ]);
    this.tree.set('A', [folder('A/B', 'B')]);
    this.tree.set('A/B', [file('A/B/deep.mkv', 'deep.mkv', 1)]);
  }

  async list(path: string): Promise<MediaItem[]> {
    return this.tree.get(path) ?? [];
  }
}

// Builds a chain d1/d2/.../dN where each level holds fN.mkv. A file under a
// directory of depth d is collected only when that directory was enqueued
// (depth <= Limits.MAX_SCAN_DEPTH).
class DeepSource implements ScanSource {
  private limit: number;

  constructor(limit: number) {
    this.limit = limit;
  }

  async list(path: string): Promise<MediaItem[]> {
    if (path === '') {
      return [folder('d1', 'd1')];
    }
    const depth = path.split('/').length;
    const items: MediaItem[] = [file(path + '/f' + depth + '.mkv', 'f' + depth + '.mkv', depth)];
    if (depth < this.limit + 1) {
      const child = path + '/d' + (depth + 1);
      items.push(folder(child, 'd' + (depth + 1)));
    }
    return items;
  }
}

// Root listing fails outright: scanAll must report the scan as failed rather
// than treat the tree as empty (which would look like "no files").
class ThrowingSource implements ScanSource {
  async list(path: string): Promise<MediaItem[]> {
    throw new Error(`list failed: ${path}`);
  }
}

export default function scannerTest() {
  describe('Scanner', () => {
    it('recursesAndFilters', 0, async () => {
      const token = new ScanToken();
      const result = await scanAll(new FakeSource(), token, () => {});
      expect(result.entries.length).assertEqual(2);
      const deep = result.entries.find((e) => e.name === 'deep.mkv');
      expect(deep?.size).assertEqual(1);
      const root = result.entries.find((e) => e.name === 'root.mkv');
      expect(root?.isDir).assertFalse();
    });
    it('excludes', 0, () => {
      expect(EXCLUDED_DIRS.includes('@eaDir')).assertTrue();
    });
    it('cancel', 0, async () => {
      const token = new ScanToken();
      token.cancel();
      const result = await scanAll(new FakeSource(), token, () => {});
      expect(result.entries.length).assertEqual(0);
    });
    it('respectsDepthLimit', 0, async () => {
      const token = new ScanToken();
      const result = await scanAll(new DeepSource(Limits.MAX_SCAN_DEPTH + 1), token, () => {});
      expect(result.entries.length).assertEqual(Limits.MAX_SCAN_DEPTH);
      expect(result.entries.find((e) => e.name === 'f' + Limits.MAX_SCAN_DEPTH + '.mkv') !== undefined).assertTrue();
      expect(result.entries.find((e) => e.name === 'f' + (Limits.MAX_SCAN_DEPTH + 1) + '.mkv') === undefined).assertTrue();
    });
    it('reportsRootFailure', 0, async () => {
      const token = new ScanToken();
      const result = await scanAll(new ThrowingSource(), token, () => {});
      expect(result.failed).assertTrue();
      expect(result.entries.length).assertEqual(0);
    });
    it('reportsProgressIncrementally', 0, async () => {
      const token = new ScanToken();
      const seen: number[] = [];
      const result = await scanAll(new FakeSource(), token, (count: number) => {
        seen.push(count);
      });
      expect(seen.length > 0).assertTrue();
      expect(seen[seen.length - 1]).assertEqual(result.entries.length);
    });
    it('tokenPauseState', 0, () => {
      const token = new ScanToken();
      expect(token.paused).assertFalse();
      token.pause();
      expect(token.paused).assertTrue();
      token.resume();
      expect(token.paused).assertFalse();
    });
  });
}
