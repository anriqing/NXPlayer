// Deterministic cool tints for folder tiles. The hash keeps a folder's color
// stable across visits, and the four families stay distinguishable without
// turning the grid into a color wheel. Values follow the graphite/cyan palette:
// slate and deep-teal families instead of the old warm sand/orange set.
export interface FolderTint {
  bg: string;
  icon: string;
}

const LIGHT: FolderTint[] = [
  { bg: '#E6F2F1', icon: '#1E7C74' },
  { bg: '#E7ECF4', icon: '#3F5B86' },
  { bg: '#ECEEF2', icon: '#5A6473' },
  { bg: '#E2EFF3', icon: '#2F6A78' }
];

const DARK: FolderTint[] = [
  { bg: '#15302E', icon: '#5FD8C8' },
  { bg: '#1C2534', icon: '#7E9CC8' },
  { bg: '#232830', icon: '#A6B0C0' },
  { bg: '#1B2A30', icon: '#6FC6CE' }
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
