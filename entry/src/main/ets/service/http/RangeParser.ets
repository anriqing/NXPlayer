export enum RangeKind {
  NONE = 'none',
  OK = 'ok',
  INVALID = 'invalid'
}

export interface RangeResult {
  kind: RangeKind;
  start: number;
  end: number;
}

export function parseRange(header: string | undefined, size: number): RangeResult {
  if (header === undefined || header === '') {
    return { kind: RangeKind.NONE, start: 0, end: size - 1 };
  }
  const match = header.match(/^bytes=(\d*)-(\d*)$/);
  if (match === null) {
    return { kind: RangeKind.INVALID, start: 0, end: 0 };
  }
  const startStr = match[1];
  const endStr = match[2];
  if (startStr === '' && endStr === '') {
    return { kind: RangeKind.INVALID, start: 0, end: 0 };
  }
  let start = 0;
  let end = size - 1;
  if (startStr === '') {
    const suffix = Number(endStr);
    if (suffix <= 0) {
      return { kind: RangeKind.INVALID, start: 0, end: 0 };
    }
    start = Math.max(0, size - suffix);
  } else {
    start = Number(startStr);
    end = endStr === '' ? size - 1 : Math.min(Number(endStr), size - 1);
  }
  if (start > end || start >= size) {
    return { kind: RangeKind.INVALID, start: 0, end: 0 };
  }
  return { kind: RangeKind.OK, start: start, end: end };
}
