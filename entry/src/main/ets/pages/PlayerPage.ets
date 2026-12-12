import { PlayerParams } from '../common/NavigationRoutes';

// Placeholder replaced by the real player in a later task.
@Component
export struct PlayerPage {
  params: PlayerParams = { sourceId: '', path: '' };

  build() {
    Column() {
      Text('PlayerPage')
    }
  }
}
