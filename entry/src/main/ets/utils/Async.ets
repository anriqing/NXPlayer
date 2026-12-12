// Rejects with Error('${label} timeout') if `promise` does not settle within
// `ms`. Native media calls (metadata/frame extraction, SMB-backed HTTP reads)
// can hang indefinitely on a slow or broken file, so every such call is bounded
// to keep the serial thumbnail queue moving. The underlying promise keeps
// running after a timeout; only the caller's wait is cut short, and the timer is
// always cleared so a settled promise never leaves a stray callback behind.
export async function withTimeout<T>(promise: Promise<T>, ms: number, label: string): Promise<T> {
  let timer: number = -1;
  const timeout = new Promise<T>((_resolve, reject) => {
    timer = setTimeout(() => {
      reject(new Error(`${label} timeout`));
    }, ms);
  });
  try {
    return await Promise.race([promise, timeout]);
  } finally {
    if (timer >= 0) {
      clearTimeout(timer);
    }
  }
}
