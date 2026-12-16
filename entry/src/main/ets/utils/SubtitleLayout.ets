import { SubtitleBottomGap, SubtitleFontScale } from '../service/library/AppSettings';

// Pure SubtitleOverlay layout math shared with local unit tests.
export function subtitleFontVp(scale: SubtitleFontScale): number {
  if (scale === 'small') {
    return 16;
  }
  if (scale === 'large') {
    return 26;
  }
  if (scale === 'xlarge') {
    return 32;
  }
  return 20;
}

export function subtitleBottomVp(gap: SubtitleBottomGap, controlsVisible: boolean,
  locked: boolean): number {
  let base = 88;
  if (gap === 'low') {
    base = 40;
  } else if (gap === 'high') {
    base = 136;
  }
  if (controlsVisible && !locked) {
    return Math.max(base, 180);
  }
  return base;
}
