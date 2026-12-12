import { socket } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { FileType } from '../../utils/FileType';
import { Limits } from '../../common/Constants';
import { parseRange, RangeKind } from './RangeParser';
import { RangeReader, WindowCache } from './ReadAheadCache';

interface StreamEntry {
  fileId: string;
  name: string;
  size: number;
  cache: WindowCache;
  lastUsed: number;
}

export class LocalHttpServer {
  private server: socket.TCPSocketServer | undefined = undefined;
  private streams: Map<string, StreamEntry> = new Map<string, StreamEntry>();
  private currentPort: number = 0;
  private seq: number = 0;
  private active: number = 0;
  private idleTimer: number = -1;
  private stopping: boolean = false;
  private decoder: util.TextDecoder = util.TextDecoder.create('utf-8');

  port(): number {
    return this.currentPort;
  }

  async ensureStarted(): Promise<number> {
    if (this.server !== undefined) {
      // A caller actively needs the proxy: cancel any pending idle shutdown.
      this.clearIdleTimer();
      return this.currentPort;
    }
    for (let p = Limits.HTTP_PORT_START; p <= Limits.HTTP_PORT_END; p++) {
      const srv = socket.constructTCPSocketServerInstance();
      try {
        await srv.listen({ address: '127.0.0.1', port: p });
        // The platform may silently fall back to a random port when the requested
        // one is busy; verify the port that was actually bound.
        const bound = await srv.getLocalAddress();
        if (bound.port !== undefined && bound.port !== p) {
          await srv.close();
          continue;
        }
        srv.on('connect', (client: socket.TCPSocketConnection) => {
          this.onConnection(client);
        });
        // Starting fresh: drop any stale idle countdown from a previous life.
        this.clearIdleTimer();
        this.server = srv;
        this.currentPort = p;
        return p;
      } catch (e) {
        // Release the candidate listener so a failed bind/verification cannot
        // leave a server open behind us.
        try {
          await srv.close();
        } catch (closeErr) {
        }
      }
    }
    throw new Error('No free local port');
  }

  register(name: string, size: number, reader: RangeReader): string {
    const fileId = `f${++this.seq}x${Math.floor(Math.random() * 1000000).toString(36)}`;
    this.streams.set(fileId, {
      fileId: fileId,
      name: name,
      size: size,
      cache: new WindowCache(reader, size, Limits.READ_AHEAD_WINDOW),
      lastUsed: Date.now()
    });
    return fileId;
  }

  unregister(fileId: string): void {
    this.streams.delete(fileId);
    // Re-arm the idle countdown: if this was the last stream and no connection
    // is open, the server can now shut itself down. No-ops otherwise.
    this.scheduleIdleStop();
  }

  url(fileId: string): string {
    return `http://127.0.0.1:${this.currentPort}/s/${fileId}`;
  }

  private onConnection(client: socket.TCPSocketConnection): void {
    if (this.active >= Limits.HTTP_MAX_CONNECTIONS) {
      client.close().catch(() => {});
      return;
    }
    this.active++;
    let buffer: Uint8Array = new Uint8Array(0);
    let handled: boolean = false;
    client.on('message', (info: socket.SocketMessageInfo) => {
      if (handled) {
        return;
      }
      buffer = this.concat(buffer, new Uint8Array(info.message));
      const text = this.decoder.decodeToString(buffer);
      const end = text.indexOf('\r\n\r\n');
      if (end >= 0) {
        handled = true;
        buffer = new Uint8Array(0);
        this.handleRequest(client, text.substring(0, end)).catch((err: BusinessError) => {
          client.close().catch(() => {});
        });
      }
    });
    client.on('close', () => {
      this.active = Math.max(0, this.active - 1);
      this.scheduleIdleStop();
    });
    client.on('error', (err: BusinessError) => {
      client.close().catch(() => {});
    });
  }

  private clearIdleTimer(): void {
    if (this.idleTimer >= 0) {
      clearTimeout(this.idleTimer);
      this.idleTimer = -1;
    }
  }

  private scheduleIdleStop(): void {
    // Only idle-stop when no connection is open AND no stream is registered.
    // A paused player keeps its stream registered and may resume later, so
    // stopping then would drop its fileId and potentially change the port.
    if (this.active > 0 || this.streams.size > 0) {
      return;
    }
    this.clearIdleTimer();
    this.idleTimer = setTimeout(() => {
      this.idleTimer = -1;
      // Re-check at fire time: state may have changed since scheduling.
      if (this.active === 0 && this.streams.size === 0) {
        this.stop().catch(() => {});
      }
    }, 30000);
  }

  private concat(a: Uint8Array, b: Uint8Array): Uint8Array {
    const out = new Uint8Array(a.length + b.length);
    out.set(a, 0);
    out.set(b, a.length);
    return out;
  }

  private async handleRequest(client: socket.TCPSocketConnection, head: string): Promise<void> {
    const lines = head.split('\r\n');
    const parts = lines[0].split(' ');
    if (parts.length < 3) {
      await this.respond(client, 400, 'Bad Request', '', new Uint8Array(0));
      return;
    }
    const method = parts[0];
    const target = parts[1];
    const headers: Map<string, string> = new Map<string, string>();
    for (let i = 1; i < lines.length; i++) {
      const idx = lines[i].indexOf(':');
      if (idx > 0) {
        headers.set(lines[i].substring(0, idx).trim().toLowerCase(), lines[i].substring(idx + 1).trim());
      }
    }
    if (method !== 'GET' && method !== 'HEAD') {
      await this.respond(client, 405, 'Method Not Allowed', '', new Uint8Array(0));
      return;
    }
    const prefix = '/s/';
    if (!target.startsWith(prefix)) {
      await this.respond(client, 404, 'Not Found', '', new Uint8Array(0));
      return;
    }
    const entry = this.streams.get(target.substring(prefix.length).split('?')[0]);
    if (entry === undefined) {
      await this.respond(client, 404, 'Not Found', '', new Uint8Array(0));
      return;
    }
    entry.lastUsed = Date.now();
    const range = parseRange(headers.get('range'), entry.size);
    if (range.kind === RangeKind.INVALID) {
      await this.respond(client, 416, 'Range Not Satisfiable', `Content-Range: bytes */${entry.size}\r\n`, new Uint8Array(0));
      return;
    }
    const start = range.kind === RangeKind.OK ? range.start : 0;
    const end = range.kind === RangeKind.OK ? range.end : entry.size - 1;
    const length = end - start + 1;
    const status = range.kind === RangeKind.OK ? 206 : 200;
    const extra = range.kind === RangeKind.OK ? `Content-Range: bytes ${start}-${end}/${entry.size}\r\n` : '';
    if (method === 'HEAD') {
      await this.sendHeaders(client, status, entry.name, length, extra);
      client.close().catch(() => {});
      return;
    }
    await this.sendHeaders(client, status, entry.name, length, extra);
    // Stream the range chunk by chunk. Each read is bounded by CHUNK and by the
    // WindowCache's own window budget (8 MB x 2), so memory never scales with
    // the requested length, even for `Range: bytes=0-` or a plain GET.
    let sent = 0;
    const CHUNK = 1024 * 1024;
    try {
      while (sent < length) {
        const n = Math.min(CHUNK, length - sent);
        const chunk = new Uint8Array(await entry.cache.read(start + sent, n));
        await client.send({ data: chunk.buffer });
        sent += n;
      }
    } catch (e) {
      // Headers are already on the wire; a second HTTP response here would be
      // parsed as body bytes. Just drop the connection.
    } finally {
      client.close().catch(() => {});
    }
  }

  private async sendHeaders(client: socket.TCPSocketConnection, status: number, name: string, length: number, extra: string): Promise<void> {
    const head = `HTTP/1.1 ${status} ${status === 206 ? 'Partial Content' : 'OK'}\r\n` +
      `Content-Type: ${FileType.contentType(name)}\r\n` +
      `Accept-Ranges: bytes\r\n` +
      `Content-Length: ${length}\r\n` +
      extra +
      `Connection: close\r\n\r\n`;
    await client.send({ data: head });
  }

  private async respond(client: socket.TCPSocketConnection, status: number, reason: string, extra: string, body: Uint8Array): Promise<void> {
    const head = `HTTP/1.1 ${status} ${reason}\r\n` +
      `Content-Type: application/octet-stream\r\n` +
      `Accept-Ranges: bytes\r\n` +
      `${extra}` +
      `Content-Length: ${body.length}\r\n` +
      `Connection: close\r\n\r\n`;
    await client.send({ data: head });
    if (body.length > 0) {
      await client.send({ data: body.buffer });
    }
    client.close().catch(() => {});
  }

  async stop(): Promise<void> {
    // Guard against a manual stop racing the idle timer: a second entry would
    // otherwise close an already-closing server.
    if (this.stopping) {
      return;
    }
    this.stopping = true;
    this.clearIdleTimer();
    // Capture and null the server before awaiting close() so a racing caller
    // never sees a half-closed server.
    const srv = this.server;
    this.server = undefined;
    try {
      if (srv !== undefined) {
        await srv.close();
        this.currentPort = 0;
      }
    } finally {
      this.streams.clear();
      this.active = 0;
      this.stopping = false;
    }
  }
}
