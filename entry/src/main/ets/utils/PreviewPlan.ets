export interface PreviewPlan {
  count: number;
  intervalMs: number;
}

// 60 frames cover long videos at a fixed cost; short clips use one frame per
// second so a 10s file does not produce 60 near-identical previews.
export function planFor(durationMs: number): PreviewPlan {
  if (!Number.isFinite(durationMs) || durationMs <= 0) {
    return { count: 0, intervalMs: 0 };
  }
  if (durationMs < 60000) {
    const count = Math.max(1, Math.ceil(durationMs / 1000));
    return { count: count, intervalMs: durationMs / count };
  }
  return { count: 60, intervalMs: durationMs / 60 };
}

export function indexFor(positionMs: number, plan: PreviewPlan): number {
  if (plan.count <= 0 || plan.intervalMs <= 0) {
    return -1;
  }
  const raw = Math.floor(Math.max(0, positionMs) / plan.intervalMs);
  return Math.min(plan.count - 1, Math.max(0, raw));
}

export function timeForIndex(index: number, plan: PreviewPlan): number {
  if (plan.count <= 0) {
    return 0;
  }
  return Math.min(plan.count - 1, Math.max(0, index)) * plan.intervalMs;
}
