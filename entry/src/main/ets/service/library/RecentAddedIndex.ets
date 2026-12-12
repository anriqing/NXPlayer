import { MediaItem, RecentEntry } from '../../model/Types';
import { Limits } from '../../common/Constants';
import { TimeFormat, TimeGroup } from '../../utils/TimeFormat';

export { RecentEntry };

// Keys are "<sourceId><NUL><path>". NUL is built via fromCharCode so the
// source stays free of raw control bytes. This matches LibraryStore and
// ProgressStore.
const SEP: string = String.fromCharCode(0);

export function entryKey(sourceId: string, path: string): string {
  return `${sourceId}${SEP}${path}`;
}

// Baseline contract: the caller must set Source.baselineAt to a time AFTER the
// baseline scan's scanStart (the scanner does this). Baseline entries get
// firstSeen = scanStart, and isEntryNew treats firstSeen >= baselineAt as new;
// if baselineAt were <= scanStart, every baseline entry would show NEW.
export interface MergeInput {
  sourceId: string;
  items: MediaItem[];
  scanStart: number;
  baselineMode: boolean;
  // A partial scan (timed out or entry-capped) did not see the whole tree, so
  // unseen old entries must be kept verbatim rather than marked missing.
  partial?: boolean;
}

export function mergeEntries(oldEntries: RecentEntry[], input: MergeInput, now: number): RecentEntry[] {
  const oldMap: Map<string, RecentEntry> = new Map();
  for (const entry of oldEntries) {
    oldMap.set(entry.key, entry);
  }
  const seen: Set<string> = new Set();
  const result: RecentEntry[] = [];
  for (const item of input.items) {
    const key = entryKey(input.sourceId, item.path);
    seen.add(key);
    const prev = oldMap.get(key);
    const entry: RecentEntry = {
      key: key,
      sourceId: input.sourceId,
      path: item.path,
      name: item.name,
      size: item.size,
      firstSeen: prev === undefined ? input.scanStart : prev.firstSeen,
      lastSeen: now,
      modified: item.mtime ?? (prev === undefined ? undefined : prev.modified),
      durationMs: item.durationMs ?? (prev === undefined ? undefined : prev.durationMs),
      missing: false,
      hidden: prev === undefined ? false : prev.hidden
    };
    result.push(entry);
  }
  oldMap.forEach((prev: RecentEntry, key: string) => {
    if (seen.has(key)) {
      return;
    }
    if (input.partial === true) {
      // Did not finish scanning: absence proves nothing, so keep the entry
      // exactly as it was (missing/lastSeen untouched, no 7-day cleanup).
      result.push(prev);
      return;
    }
    if (now - prev.lastSeen > Limits.MISSING_CLEANUP_DAYS * 86400000) {
      return;
    }
    const missing: RecentEntry = {
      key: prev.key,
      sourceId: prev.sourceId,
      path: prev.path,
      name: prev.name,
      size: prev.size,
      firstSeen: prev.firstSeen,
      lastSeen: prev.lastSeen,
      modified: prev.modified,
      durationMs: prev.durationMs,
      missing: true,
      hidden: prev.hidden
    };
    result.push(missing);
  });
  result.sort((a, b) => (b.modified ?? b.firstSeen) - (a.modified ?? a.firstSeen));
  return result;
}

export function visibleEntries(entries: RecentEntry[], sourceId: string | undefined, now: number,
  baselineAt: number): RecentEntry[] {
  return entries.filter((e) => {
    if (e.hidden === true) {
      return false;
    }
    if (sourceId !== undefined && e.sourceId !== sourceId) {
      return false;
    }
    return true;
  });
}

export function groupEntries(entries: RecentEntry[], now: number): Map<TimeGroup, RecentEntry[]> {
  const groups: Map<TimeGroup, RecentEntry[]> = new Map();
  const order: TimeGroup[] = [TimeGroup.TODAY, TimeGroup.YESTERDAY, TimeGroup.THIS_WEEK, TimeGroup.EARLIER];
  for (const group of order) {
    groups.set(group, []);
  }
  for (const entry of entries) {
    const ts = entry.modified ?? entry.firstSeen;
    const group = TimeFormat.groupFor(ts, now);
    const list = groups.get(group);
    if (list !== undefined) {
      list.push(entry);
    }
  }
  return groups;
}

export function isEntryNew(entry: RecentEntry, baselineAt: number, now: number): boolean {
  if (entry.missing === true) {
    return false;
  }
  return TimeFormat.isNew(entry.firstSeen, baselineAt, now);
}
