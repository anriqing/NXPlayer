// Track-behavior decision from the P0 probe on PCE-W30 (tablet, API 24,
// 2026-12-16, docs/spike/2026-12-16-track-probe.md): embedded subtitle track is
// selectable and subtitleUpdate delivers text/timing, so path 1 (self-render)
// is used. Whether the system also draws the subtitle was not separately
// confirmed visually. HOP-AL10 (API 26) has still not been re-probed; adjust
// this constant if that device shows different behavior. All three embedded
// subtitle paths in PlayerPage are gated on it so switching this one constant
// changes behavior everywhere.
export type TrackSupport = 'selfRender' | 'systemRender' | 'unsupported';

export const TRACK_SUPPORT: TrackSupport = 'selfRender';

// Total budget for track enumeration + restore before resume-seek/play (SPEC B4).
export const TRACK_RESTORE_BUDGET_MS = 1200;

// P1 probe result verified on PCE-W30 (API 24, 2026-12-16): whether selectTrack
// may be called while AVPlayer is in 'prepared' (audio select succeeded in
// prepared, playing, and paused). When false, restore falls back to a single
// best-effort pass on the first 'playing' state without blocking startup.
export const SELECT_TRACK_IN_PREPARED: boolean = true;
