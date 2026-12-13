export function clampVolume(level: number, min: number, max: number): number {
  if (!Number.isFinite(level) || !Number.isFinite(min) || !Number.isFinite(max) || max < min) {
    return min;
  }
  return Math.max(min, Math.min(max, Math.round(level)));
}

export function volumePercent(level: number, min: number, max: number): number {
  if (!Number.isFinite(level) || !Number.isFinite(min) || !Number.isFinite(max) || max <= min) {
    return 0;
  }
  const clamped = clampVolume(level, min, max);
  return Math.round((clamped - min) * 100 / (max - min));
}
