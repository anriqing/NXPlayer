import { MediaItem } from '../../model/Types';
import { MediaSource } from '../media/MediaSource';
import { AppContext } from '../../common/AppContext';
import { mediaKey } from '../../common/MediaKeys';
import { folderCovers } from './FolderCovers';
import { ThumbToken } from '../thumb/ThumbPolicy';

// Resolves one frame for a folder through its representative video. A manual
// cover wins; otherwise the serial thumbnail pipeline generates and caches it,
// so the SMB reads stay bounded and repeated visits are cache hits.
export class FolderCoverLoader {
  static load(source: MediaSource | undefined, sourceId: string, folderPath: string,
    onReady: (uri: string) => void, token?: ThumbToken): void {
    if (source === undefined) {
      return;
    }
    const ref = folderCovers.get(sourceId, folderPath);
    if (ref === undefined) {
      return;
    }
    const cover = AppContext.cover.coverUri(mediaKey(sourceId, ref.path));
    if (cover !== '') {
      onReady(cover);
      return;
    }
    const representative: MediaItem = {
      sourceId: sourceId, path: ref.path, name: ref.name,
      size: 0, isDir: false, playable: true
    };
    AppContext.thumb.request(source, representative, (path: string) => onReady(path), token)
      .catch((err: Error) => {
        console.warn(`请求文件夹封面失败: ${err.message}`);
      });
  }
}
