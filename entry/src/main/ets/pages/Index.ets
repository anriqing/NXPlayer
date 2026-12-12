import { SourcesPage } from './SourcesPage';
import { BrowsePage } from './BrowsePage';
import { RecentAddedPage } from './RecentAddedPage';
import { PlayerPage } from './PlayerPage';
import { SettingsPage } from './SettingsPage';
import { HistoryPage } from './HistoryPage';
import { SearchPage } from './SearchPage';
import { FavoritesPage } from './FavoritesPage';
import { GlobalSettingsPage } from './GlobalSettingsPage';
import { Routes, BrowseParams, PlayerParams } from '../common/NavigationRoutes';

@Entry
@Component
struct Index {
  @Provide('pathStack') pathStack: NavPathStack = new NavPathStack();

  @Builder
  pageMap(name: string, param: Object) {
    if (name === Routes.BROWSE) {
      BrowsePage({ params: param as BrowseParams })
    } else if (name === Routes.RECENT) {
      RecentAddedPage()
    } else if (name === Routes.PLAYER) {
      PlayerPage({ params: param as PlayerParams })
    } else if (name === Routes.SETTINGS) {
      SettingsPage({ sourceId: param as string })
    } else if (name === Routes.HISTORY) {
      HistoryPage()
    } else if (name === Routes.SEARCH) {
      SearchPage()
    } else if (name === Routes.FAVORITES) {
      FavoritesPage()
    } else if (name === Routes.SETTINGS_GENERAL) {
      GlobalSettingsPage()
    }
  }

  build() {
    Navigation(this.pathStack) {
      SourcesPage()
    }
    .navDestination(this.pageMap)
    .hideTitleBar(true)
    .mode(NavigationMode.Stack)
  }
}
