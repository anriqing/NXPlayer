import { Limits } from '../../common/Constants';

export const PARTIAL_RETRY_MS: number = 120000;

// A source is scanned when the caller forces it, when its baseline never
// completed and the last partial attempt is old enough, or when a completed
// baseline is older than the incremental window.
export function shouldScan(lastScanAt: number, baselineDone: boolean, now: number,
  force: boolean): boolean {
  if (force) {
    return true;
  }
  if (!baselineDone) {
    return lastScanAt <= 0 || now - lastScanAt >= PARTIAL_RETRY_MS;
  }
  return lastScanAt <= 0 || now - lastScanAt >= Limits.INCREMENTAL_MIN_INTERVAL_MS;
}
