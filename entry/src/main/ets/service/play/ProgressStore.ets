import { ProgressRecord } from '../../model/Types';

// Minimal persistence stub. Replaced with the full implementation in a later
// task; ProgressRecord lives in model/Types so there is a single definition.
export class ProgressStore {
  private path: string;

  constructor(path: string) {
    this.path = path;
  }

  load(): void {
  }

  save(): void {
  }
}
