import { Limits } from '../common/Constants';

export function ratioOf(positionMs: number, durationMs: number): number {
  if (durationMs <= 0) {
    return 0;
  }
  return Math.max(0, Math.min(1, positionMs / durationMs));
}

export function remainingMs(positionMs: number, durationMs: number): number {
  if (durationMs <= 0) {
    return 0;
  }
  return Math.max(0, durationMs - Math.max(0, positionMs));
}

export function isFinished(positionMs: number, durationMs: number): boolean {
  if (durationMs <= 0) {
    return false;
  }
  return remainingMs(positionMs, durationMs) <= Limits.RESUME_END_MARGIN_MS ||
    ratioOf(positionMs, durationMs) >= 0.95;
}

export function isContinueWatching(positionMs: number, durationMs: number): boolean {
  return positionMs >= Limits.RESUME_MIN_POS_MS && !isFinished(positionMs, durationMs);
}

export function remainingLabel(positionMs: number, durationMs: number): string {
  const rest = remainingMs(positionMs, durationMs);
  if (rest <= 0) {
    return '已看完';
  }
  const seconds = Math.ceil(rest / 1000);
  if (seconds < 60) {
    return `剩 ${seconds} 秒`;
  }
  const minutes = Math.ceil(seconds / 60);
  return `剩 ${minutes} 分钟`;
}
