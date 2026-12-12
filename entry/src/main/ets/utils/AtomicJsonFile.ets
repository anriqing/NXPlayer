import { fileIo as fs } from '@kit.CoreFileKit';

export class AtomicJsonFile {
  static ensureDir(dir: string): void {
    if (!fs.accessSync(dir)) {
      fs.mkdirSync(dir, true);
    }
  }

  static read<T>(path: string, fallback: T): T {
    try {
      if (!fs.accessSync(path)) {
        return fallback;
      }
      const text = fs.readTextSync(path);
      return JSON.parse(text) as T;
    } catch (e) {
      return fallback;
    }
  }

  static write(path: string, value: Object): void {
    const tmp = `${path}.tmp`;
    const file = fs.openSync(tmp, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, JSON.stringify(value));
    } finally {
      fs.closeSync(file);
    }
    fs.renameSync(tmp, path);
  }
}
