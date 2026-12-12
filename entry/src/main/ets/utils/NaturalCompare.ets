function isDigit(ch: string): boolean {
  return ch >= '0' && ch <= '9';
}

export function naturalCompare(a: string, b: string): number {
  let ia = 0;
  let ib = 0;
  while (ia < a.length && ib < b.length) {
    const ca = a.charAt(ia);
    const cb = b.charAt(ib);
    if (isDigit(ca) && isDigit(cb)) {
      let na = 0;
      while (ia < a.length && isDigit(a.charAt(ia))) {
        na = na * 10 + (a.charCodeAt(ia) - 48);
        ia++;
      }
      let nb = 0;
      while (ib < b.length && isDigit(b.charAt(ib))) {
        nb = nb * 10 + (b.charCodeAt(ib) - 48);
        ib++;
      }
      if (na !== nb) {
        return na - nb;
      }
    } else {
      const la = ca.toLowerCase();
      const lb = cb.toLowerCase();
      if (la !== lb) {
        return la < lb ? -1 : 1;
      }
      ia++;
      ib++;
    }
  }
  return (a.length - ia) - (b.length - ib);
}
