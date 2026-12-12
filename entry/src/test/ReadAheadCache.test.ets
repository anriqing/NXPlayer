import { describe, it, expect } from '@ohos/hypium';
import { WindowCache, RangeReader, alignWindows } from '../main/ets/service/http/ReadAheadCache';

class FakeReader implements RangeReader {
  private data: Uint8Array;
  calls: number = 0;

  constructor(size: number) {
    this.data = new Uint8Array(size);
    for (let i = 0; i < size; i++) {
      this.data[i] = i % 251;
    }
  }

  async read(offset: number, length: number): Promise<ArrayBuffer> {
    this.calls++;
    return this.data.slice(offset, offset + length).buffer;
  }
}

export default function readAheadCacheTest() {
  describe('ReadAheadCache', () => {
    it('singleWindow', 0, async () => {
      const reader = new FakeReader(1024);
      const cache = new WindowCache(reader, 1024, 256);
      const a = new Uint8Array(await cache.read(0, 100));
      expect(a[0]).assertEqual(0);
      expect(a[99]).assertEqual(99);
      await cache.read(100, 100);
      expect(reader.calls).assertEqual(1);
    });
    it('crossWindow', 0, async () => {
      const reader = new FakeReader(1024);
      const cache = new WindowCache(reader, 1024, 256);
      const a = new Uint8Array(await cache.read(200, 120));
      expect(a[0]).assertEqual(200);
      expect(a[119]).assertEqual(319 % 251);
      expect(reader.calls).assertEqual(2);
    });
    it('overEofRead', 0, async () => {
      const reader = new FakeReader(1024);
      const cache = new WindowCache(reader, 1024, 256);
      const buf = await cache.read(1000, 100);
      const a = new Uint8Array(buf);
      expect(buf.byteLength).assertEqual(24);
      expect(a[0]).assertEqual(1000 % 251);
      expect(a[23]).assertEqual(1023 % 251);
    });
    it('readAtEof', 0, async () => {
      const reader = new FakeReader(1024);
      const cache = new WindowCache(reader, 1024, 256);
      const buf = await cache.read(1024, 10);
      expect(buf.byteLength).assertEqual(0);
      expect(reader.calls).assertEqual(0);
    });
    it('zsizeZeroRead', 0, async () => {
      const reader = new FakeReader(1024);
      const cache = new WindowCache(reader, 1024, 256);
      const buf = await cache.read(0, 0);
      expect(buf.byteLength).assertEqual(0);
      expect(reader.calls).assertEqual(0);
    });
    it('alignWindows', 0, async () => {
      const starts = alignWindows(200, 120, 256, 1024);
      expect(starts.length).assertEqual(2);
      expect(starts[0]).assertEqual(0);
      expect(starts[1]).assertEqual(256);
    });
    it('hitCount', 0, async () => {
      const reader = new FakeReader(1024);
      const cache = new WindowCache(reader, 1024, 256);
      await cache.read(0, 10);
      expect(cache.hitCount()).assertEqual(0);
      await cache.read(10, 10);
      expect(cache.hitCount()).assertEqual(1);
      expect(reader.calls).assertEqual(1);
    });
    it('lruRefreshesOnHit', 0, async () => {
      const reader = new FakeReader(1024);
      const cache = new WindowCache(reader, 1024, 256);
      await cache.read(0, 10);     // load window A (calls 1)
      await cache.read(256, 10);   // load window B (calls 2)
      await cache.read(0, 10);     // hit A, refresh recency
      await cache.read(512, 10);   // load window C (calls 3), should evict B, not A
      await cache.read(0, 10);     // A still cached -> no new call
      expect(reader.calls).assertEqual(3);
      await cache.read(256, 10);   // B was evicted -> new call
      expect(reader.calls).assertEqual(4);
    });
  });
}
