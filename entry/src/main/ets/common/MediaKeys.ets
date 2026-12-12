const SEP: string = String.fromCharCode(0);

export function mediaKey(sourceId: string, path: string): string {
  return `${sourceId}${SEP}${path}`;
}

export function metaKey(sourceId: string, path: string, size: number): string {
  return `${sourceId}${SEP}${path}${SEP}${size}`;
}
