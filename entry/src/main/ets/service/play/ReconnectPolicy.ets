export const MAX_RECONNECT_ATTEMPTS: number = 2;

// Mid-playback drops are retried a bounded number of times. Initial open
// failures are not retried (the user just chose the file), and an unsupported
// codec/audio track (5400106) never benefits from a network retry.
export function shouldReconnect(attempt: number, playbackStarted: boolean,
  code: number): boolean {
  if (code === 5400106) {
    return false;
  }
  if (!playbackStarted && attempt === 0) {
    return false;
  }
  return attempt < MAX_RECONNECT_ATTEMPTS;
}

export function reconnectDelayMs(attempt: number): number {
  return attempt <= 1 ? 1000 : 3000;
}
