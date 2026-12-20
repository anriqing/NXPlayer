// OperationMode bit values from @ohos.fileshare OperationMode. Kept numeric so
// this planning logic stays pure and locally testable.
export const OP_READ: number = 1;
export const OP_WRITE: number = 2;
export const OP_CREATE: number = 4;
export const OP_DELETE: number = 8;
export const OP_RENAME: number = 16;

// Activation must match the mode persisted when the folder was picked. For
// older sources that never stored a mode, try the common read/write grant and
// then read-only. Broader stored modes fall back to narrower ones in case a
// ROM downgraded the original persist request.
export function activationModes(storedMode: number | undefined): number[] {
  const modes: number[] = [];
  const add = (mode: number): void => {
    if (mode > 0 && modes.indexOf(mode) < 0) {
      modes.push(mode);
    }
  };
  if (storedMode !== undefined && storedMode > 0) {
    add(storedMode);
    if ((storedMode & (OP_READ | OP_WRITE)) === (OP_READ | OP_WRITE)) {
      add(OP_READ | OP_WRITE);
    }
    if ((storedMode & OP_READ) !== 0) {
      add(OP_READ);
    }
  } else {
    add(OP_READ | OP_WRITE);
    add(OP_READ);
  }
  return modes;
}
