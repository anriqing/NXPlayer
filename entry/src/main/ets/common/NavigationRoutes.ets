// Route names used by the Navigation host in pages/Index.ets and the parameter
// payloads passed through NavPathStack.
export enum Routes {
  SOURCES = 'sources',
  BROWSE = 'browse',
  RECENT = 'recent',
  PLAYER = 'player',
  SETTINGS = 'settings',
  SETTINGS_GENERAL = 'settingsGeneral',
  FAVORITES = 'favorites',
  HISTORY = 'history',
  SEARCH = 'search'
}

export interface BrowseParams {
  sourceId: string;
  path: string;
}

export interface PlayerParams {
  sourceId: string;
  path: string;
}
