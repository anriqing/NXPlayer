// Step-based volume control: each press moves the level by 10% within [0, 1]
// and pushes the result to the player through the injected apply callback.
export class VolumeController {
  private level: number = 1;
  private apply: (value: number) => void;

  constructor(apply: (value: number) => void) {
    this.apply = apply;
  }

  current(): number {
    return this.level;
  }

  increase(): number {
    this.level = Math.min(1, this.level + 0.1);
    this.apply(this.level);
    return this.level;
  }

  decrease(): number {
    this.level = Math.max(0, this.level - 0.1);
    this.apply(this.level);
    return this.level;
  }
}
