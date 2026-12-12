import { describe, it, expect } from '@ohos/hypium';
import { http } from '@kit.NetworkKit';
import { LocalHttpServer } from '../../../main/ets/service/http/LocalHttpServer';
import { RangeReader } from '../../../main/ets/service/http/ReadAheadCache';

class MemoryReader implements RangeReader {
  private bytes: Uint8Array;

  constructor() {
    this.bytes = new Uint8Array(10000);
    for (let i = 0; i < 10000; i++) {
      this.bytes[i] = i % 256;
    }
  }

  async read(offset: number, length: number): Promise<ArrayBuffer> {
    return this.bytes.slice(offset, offset + length).buffer;
  }
}

export default function localHttpServerTest() {
  describe('LocalHttpServer', () => {
    it('range206', 0, async () => {
      const server = new LocalHttpServer();
      await server.ensureStarted();
      const id = server.register('a.mp4', 10000, new MemoryReader());
      const url = server.url(id);
      const client = http.createHttp();
      const resp = await client.request(url, {
        method: http.RequestMethod.GET,
        header: { 'Range': 'bytes=10-19' },
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      });
      expect(resp.responseCode).assertEqual(206);
      const body = new Uint8Array(resp.result as ArrayBuffer);
      expect(body.length).assertEqual(10);
      expect(body[0]).assertEqual(10);
      expect(body[9]).assertEqual(19);
      client.destroy();
      server.unregister(id);
      await server.stop();
    });
    it('range416', 0, async () => {
      const server = new LocalHttpServer();
      await server.ensureStarted();
      const id = server.register('a.mp4', 1000, new MemoryReader());
      const client = http.createHttp();
      const resp = await client.request(server.url(id), {
        method: http.RequestMethod.GET,
        header: { 'Range': 'bytes=5000-6000' }
      });
      expect(resp.responseCode).assertEqual(416);
      client.destroy();
      server.unregister(id);
      await server.stop();
    });
  });
}
