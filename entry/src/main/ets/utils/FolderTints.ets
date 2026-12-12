// Deterministic warm tints for folder tiles. The hash keeps a folder's color
// stable across visits, and the four families stay distinguishable without
// turning the grid into a color wheel.
export interface FolderTint {
  bg: string;
  icon: string;
}

const LIGHT: FolderTint[] = [
  { bg: '#F5E8D2', icon: '#B4761F' },
  { bg: '#F4E3DA', icon: '#B4552D' },
  { bg: '#ECEBDD', icon: '#77713A' },
  { bg: '#E7EAF0', icon: '#4C5F7A' }
];

const DARK: FolderTint[] = [
  { bg: '#2C2720', icon: '#E0A45C' },
  { bg: '#2E2521', icon: '#E0895F' },
  { bg: '#2A2B24', icon: '#B9B98A' },
  { bg: '#242A33', icon: '#8FA3C2' }
];

export class FolderTints {
  static of(name: string, dark: boolean): FolderTint {
    let hash: number = 0;
    for (let i = 0; i < name.length; i++) {
      hash = (hash * 31 + name.charCodeAt(i)) % 1009;
    }
    const palette = dark ? DARK : LIGHT;
    return palette[hash % palette.length];
  }
}
