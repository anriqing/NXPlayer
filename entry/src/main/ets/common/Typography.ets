// Shared type scale and control heights. Five sizes keep the hierarchy legible
// without the 9/10/11/12/13/15/16/18/24 drift the screens had before.
export class Type {
  static readonly Display: number = 22;
  static readonly Section: number = 15;
  static readonly Title: number = 15;
  static readonly Body: number = 13;
  static readonly Meta: number = 12;
  static readonly Badge: number = 11;
}

export class Control {
  static readonly Chip: number = 32;
  static readonly Primary: number = 36;
  static readonly Row: number = 44;
}
