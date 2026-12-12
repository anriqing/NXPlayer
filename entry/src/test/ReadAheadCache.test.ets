import { describe, it, expect } from '@ohos/hypium';
import { WindowCache, RangeReader } from '../main/ets/service/http/ReadAheadCache';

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
  });
}
