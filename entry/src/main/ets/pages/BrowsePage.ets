import { BrowseParams } from '../common/NavigationRoutes';

// Placeholder replaced by the real library browser in a later task.
@Component
export struct BrowsePage {
  params: BrowseParams = { sourceId: '', path: '' };

  build() {
    Column() {
      Text('BrowsePage')
    }
  }
}
