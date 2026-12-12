import { describe, it, expect } from '@ohos/hypium';
import { http } from '@kit.NetworkKit';
import { LocalHttpServer } from '../../../main/ets/service/http/LocalHttpServer';
import { RangeReader } from '../../../main/ets/service/http/ReadAheadCache';

class MemoryReader implements RangeReader {
  private bytes: Uint8Array;

  constructor(size: number = 10000) {
    this.bytes = new Uint8Array(size);
    for (let i = 0; i < size; i++) {
      this.bytes[i] = i % 256;
    }
  }

  async read(offset: number, length: number): Promise<ArrayBuffer> {
    return this.bytes.slice(offset, offset + length).buffer;
  }
}

function acceptRanges(header: Object): string {
  // The http API exposes headers as a plain Object; index access is legal on
  // Record but not on a typed interface (arkts-no-props-by-index).
  const bag = header as Record<string, string>;
  const lower = bag['accept-ranges'];
  if (lower !== undefined) {
    return lower;
  }
  const upper = bag['Accept-Ranges'];
  if (upper !== undefined) {
    return upper;
  }
  return '';
}

export default function localHttpServerTest() {
  describe('LocalHttpServer', () => {
    it('range206', 0, async () => {
      const server = new LocalHttpServer();
      const client = http.createHttp();
      try {
        await server.ensureStarted();
        const id = server.register('a.mp4', 10000, new MemoryReader());
        const resp = await client.request(server.url(id), {
          method: http.RequestMethod.GET,
          header: { 'Range': 'bytes=10-19' },
          expectDataType: http.HttpDataType.ARRAY_BUFFER
        });
        expect(resp.responseCode).assertEqual(206);
        const body = new Uint8Array(resp.result as ArrayBuffer);
        expect(body.length).assertEqual(10);
        expect(body[0]).assertEqual(10);
        expect(body[9]).assertEqual(19);
      } finally {
        client.destroy();
        await server.stop();
      }
    });
    it('range416', 0, async () => {
      const server = new LocalHttpServer();
      const client = http.createHttp();
      try {
        await server.ensureStarted();
        const id = server.register('a.mp4', 1000, new MemoryReader());
        const resp = await client.request(server.url(id), {
          method: http.RequestMethod.GET,
          header: { 'Range': 'bytes=5000-6000' }
        });
        expect(resp.responseCode).assertEqual(416);
      } finally {
        client.destroy();
        await server.stop();
      }
    });
    it('fullOpenRange', 0, async () => {
      const size = 3 * 1024 * 1024;
      const server = new LocalHttpServer();
      const client = http.createHttp();
      try {
        await server.ensureStarted();
        const id = server.register('big.mp4', size, new MemoryReader(size));
        const resp = await client.request(server.url(id), {
          method: http.RequestMethod.GET,
          header: { 'Range': 'bytes=0-' },
          expectDataType: http.HttpDataType.ARRAY_BUFFER
        });
        expect(resp.responseCode).assertEqual(206);
        expect((resp.result as ArrayBuffer).byteLength).assertEqual(size);
      } finally {
        client.destroy();
        await server.stop();
      }
    });
    it('fullNoRange', 0, async () => {
      const size = 10000;
      const server = new LocalHttpServer();
      const client = http.createHttp();
      try {
        await server.ensureStarted();
        const id = server.register('a.mp4', size, new MemoryReader());
        const resp = await client.request(server.url(id), {
          method: http.RequestMethod.GET,
          expectDataType: http.HttpDataType.ARRAY_BUFFER
        });
        expect(resp.responseCode).assertEqual(200);
        expect((resp.result as ArrayBuffer).byteLength).assertEqual(size);
        // Every response must advertise byte-range support. If the http API
        // does not surface the header here, this assertion will catch it.
        expect(acceptRanges(resp.header).toLowerCase()).assertEqual('bytes');
      } finally {
        client.destroy();
        await server.stop();
      }
    });
    it('headRequest', 0, async () => {
      const server = new LocalHttpServer();
      const client = http.createHttp();
      try {
        await server.ensureStarted();
        const id = server.register('a.mp4', 10000, new MemoryReader());
        const resp = await client.request(server.url(id), {
          method: http.RequestMethod.HEAD,
          header: { 'Range': 'bytes=0-9' }
        });
        expect(resp.responseCode).assertEqual(206);
        if (typeof resp.result === 'string') {
          expect((resp.result as string).length).assertEqual(0);
        } else {
          expect((resp.result as ArrayBuffer).byteLength).assertEqual(0);
        }
      } finally {
        client.destroy();
        await server.stop();
      }
    });
  });
}
