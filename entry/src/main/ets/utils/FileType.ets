const PLAYABLE: string[] = [
  'mp4', 'm4v', 'mkv', 'ts', 'm2ts', 'mov', 'avi', 'rmvb', 'rm',
  'wmv', 'asf', 'webm', 'flv', 'mpg', 'mpeg', 'vob', '3gp', '3g2', 'f4v'
];
const DISPLAYED: string[] = PLAYABLE.slice();
const CONTENT_TYPES: Map<string, string> = new Map<string, string>([
  ['mp4', 'video/mp4'],
  ['m4v', 'video/x-m4v'],
  ['mkv', 'video/x-matroska'],
  ['webm', 'video/webm'],
  ['ts', 'video/mp2t'],
  ['m2ts', 'video/mp2t'],
  ['mov', 'video/quicktime'],
  ['avi', 'video/x-msvideo'],
  ['wmv', 'video/x-ms-wmv'],
  ['asf', 'video/x-ms-asf'],
  ['flv', 'video/x-flv'],
  ['rmvb', 'video/vnd.rn-realvideo'],
  ['rm', 'video/vnd.rn-realvideo'],
  ['mpg', 'video/mpeg'],
  ['mpeg', 'video/mpeg'],
  ['vob', 'video/mpeg'],
  ['3gp', 'video/3gpp'],
  ['3g2', 'video/3gpp2'],
  ['f4v', 'video/x-f4v']
]);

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
    return CONTENT_TYPES.get(FileType.ext(name)) ?? 'video/mp4';
  }
}
