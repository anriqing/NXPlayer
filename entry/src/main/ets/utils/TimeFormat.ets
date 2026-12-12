export enum TimeGroup {
  TODAY = 'today',
  YESTERDAY = 'yesterday',
  THIS_WEEK = 'thisWeek',
  EARLIER = 'earlier'
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

function startOfDay(ts: number): number {
  const d = new Date(ts);
  d.setHours(0, 0, 0, 0);
  return d.getTime();
}

export class TimeFormat {
  static duration(ms: number): string {
    if (!Number.isFinite(ms) || ms < 0) {
      return '--:--';
    }
    const total = Math.floor(ms / 1000);
    const h = Math.floor(total / 3600);
    const m = Math.floor((total % 3600) / 60);
    const s = total % 60;
    if (h > 0) {
      return `${h}:${pad2(m)}:${pad2(s)}`;
    }
    return `${m}:${pad2(s)}`;
  }

  // Local calendar date as YYYY-MM-DD; empty for missing/invalid timestamps.
  static date(ts: number): string {
    if (!Number.isFinite(ts) || ts <= 0) {
      return '';
    }
    const d = new Date(ts);
    return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
  }

  static groupFor(ts: number, now: number): TimeGroup {
    const todayStart = startOfDay(now);
    if (ts >= todayStart) {
      return TimeGroup.TODAY;
    }
    if (ts >= todayStart - 86400000) {
      return TimeGroup.YESTERDAY;
    }
    const day = new Date(todayStart).getDay();
    const mondayOffset = (day + 6) % 7;
    const weekStart = todayStart - mondayOffset * 86400000;
    if (ts >= weekStart) {
      return TimeGroup.THIS_WEEK;
    }
    return TimeGroup.EARLIER;
  }

  static isNew(firstSeen: number, baselineAt: number, now: number): boolean {
    if (firstSeen < baselineAt) {
      return false;
    }
    return now - firstSeen <= 7 * 86400000;
  }
}
