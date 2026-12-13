export interface PreviewPlan {
  count: number;
  intervalMs: number;
}

export const PREVIEW_PLAN_VERSION: number = 2;

export interface PreviewMeta {
  version: number;
  durationMs: number;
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

// A strip is reusable only when it was built by the current plan version for
// the same duration. Without this an older/partial strip (for example one
// generated before the player reported the real duration) would be mistaken
// for a full-video preview.
export function isPreviewMetaCompatible(meta: PreviewMeta | undefined,
  durationMs: number, plan: PreviewPlan): boolean {
  if (meta === undefined || plan.count <= 0) {
    return false;
  }
  return meta.version === PREVIEW_PLAN_VERSION &&
    meta.count === plan.count &&
    Math.abs(meta.durationMs - durationMs) <= 2000 &&
    Math.abs(meta.intervalMs - plan.intervalMs) <= 1;
}
