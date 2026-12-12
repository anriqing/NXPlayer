// Accepts HH:MM:SS, MM:SS, or a plain number of seconds. Returns milliseconds,
// or undefined for malformed/negative input. Minutes/seconds must be 0-59.
export function parseTimecode(text: string): number | undefined {
  const value = text.trim();
  if (value === '') {
    return undefined;
  }
  const parts = value.split(':');
  if (parts.length > 3) {
    return undefined;
  }
  if (parts.length === 1) {
    const seconds = Number(parts[0]);
    return Number.isFinite(seconds) && seconds >= 0
      ? Math.floor(seconds * 1000) : undefined;
  }
  let total = 0;
  for (let i = 0; i < parts.length; i++) {
    const part = parts[i].trim();
    if (part === '') {
      return undefined;
    }
    const n = Number(part);
    if (!Number.isInteger(n) || n < 0) {
      return undefined;
    }
    if (i > 0 && n >= 60) {
      return undefined;
    }
    total = total * 60 + n;
  }
  return total * 1000;
}
