const PLAYABLE: string[] = ['mp4', 'm4v', 'mkv', 'ts', 'm2ts'];
const DISPLAYED: string[] = ['mp4', 'm4v', 'mkv', 'ts', 'm2ts', 'mov', 'avi', 'rmvb', 'wmv', 'webm', 'flv'];

export class FileType {
  static ext(name: string): string {
    const dot = name.lastIndexOf('.');
    if (dot < 0) {
      return '';
    }
    return name.substring(dot + 1).toLowerCase();
  }

  static isVideo(name: string): boolean {
    return DISPLAYED.includes(FileType.ext(name));
  }

  static isPlayable(name: string): boolean {
    return PLAYABLE.includes(FileType.ext(name));
  }

  static contentType(name: string): string {
    const ext = FileType.ext(name);
    if (ext === 'mkv') {
      return 'video/x-matroska';
    }
    if (ext === 'ts' || ext === 'm2ts') {
      return 'video/mp2t';
    }
    return 'video/mp4';
  }
}
