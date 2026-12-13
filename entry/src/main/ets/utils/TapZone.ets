export type TapZone = 'back' | 'toggle' | 'forward';

export function tapZoneFor(x: number, width: number): TapZone {
  if (!Number.isFinite(width) || width <= 0) {
    return 'toggle';
  }
  const third = width / 3;
  if (x < third) {
    return 'back';
  }
  if (x >= width - third) {
    return 'forward';
  }
  return 'toggle';
}
