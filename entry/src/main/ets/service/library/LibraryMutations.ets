import { MediaItem, RecentEntry } from '../../model/Types';
import { mediaKey } from '../../common/MediaKeys';
import { HistoryStore } from '../play/HistoryStore';
import { ProgressStore } from '../play/ProgressStore';
import { PlaybackQueue } from '../play/PlaybackQueue';
import { PlaybackPrefsStore } from '../play/PlaybackPrefsStore';
import { FavoritesStore } from './FavoritesStore';
import { RecentIndexStore } from './RecentIndexStore';
import { LibraryStore } from './LibraryStore';
import { MediaMetaStore } from './MediaMetaStore';
import { SourceStore } from './SourceStore';
import { CredentialStore } from './CredentialStore';
import { CoverService } from '../thumb/CoverService';
import { ThumbnailService } from '../thumb/ThumbnailService';
import { MediaSourceFactory } from '../media/MediaSourceFactory';
import { SmbClientFactory } from '../smb/SmbClientFactory';

// Keeps every derived store consistent after a file or source changes on disk.
// A write operation must succeed before these methods run; a failed mutation is
// logged but never rolls the file operation back.
export class LibraryMutations {
  private history: HistoryStore = new HistoryStore('');
  private progress: ProgressStore = new ProgressStore('');
  private favorites: FavoritesStore = new FavoritesStore('');
  private queue: PlaybackQueue = new PlaybackQueue();
  private recentIndex: RecentIndexStore = new RecentIndexStore('');
  private library: LibraryStore = new LibraryStore();
  private cover: CoverService = new CoverService();
  private thumb: ThumbnailService = new ThumbnailService();
  private meta: MediaMetaStore = new MediaMetaStore('');
  private sources: SourceStore = new SourceStore('');
  private credentials: CredentialStore = new CredentialStore();
  private prefs: PlaybackPrefsStore = new PlaybackPrefsStore('');
  private sourcesChanged: () => void = () => {};
  private configured: boolean = false;

  configure(history: HistoryStore, progress: ProgressStore, favorites: FavoritesStore,
    queue: PlaybackQueue, recentIndex: RecentIndexStore, library: LibraryStore,
    cover: CoverService, thumb: ThumbnailService, meta: MediaMetaStore,
    sources: SourceStore, credentials: CredentialStore, prefs: PlaybackPrefsStore,
    sourcesChanged: () => void): void {
    this.history = history;
    this.progress = progress;
    this.favorites = favorites;
    this.queue = queue;
    this.recentIndex = recentIndex;
    this.library = library;
    this.cover = cover;
    this.thumb = thumb;
    this.meta = meta;
    this.sources = sources;
    this.credentials = credentials;
    this.prefs = prefs;
    this.sourcesChanged = sourcesChanged;
    this.configured = true;
  }

  async onRemoved(sourceId: string, item: MediaItem): Promise<void> {
    if (!this.configured) {
      return;
    }
    const key = mediaKey(sourceId, item.path);
    try {
      this.history.remove(sourceId, item.path);
      this.history.save();
    } catch (e) {
      console.warn(`删除历史失败: ${(e as Error).message}`);
    }
    try {
      const progressKey = await ProgressStore.keyOf(sourceId, item.path, item.size);
      this.progress.remove(progressKey);
      this.progress.save();
    } catch (e) {
      console.warn(`删除进度失败: ${(e as Error).message}`);
    }
    try {
      this.favorites.remove(sourceId, item.path);
      this.favorites.save();
    } catch (e) {
      console.warn(`删除收藏失败: ${(e as Error).message}`);
    }
    this.queue.removePath(sourceId, item.path);
    try {
      this.cover.restoreDefault(key);
    } catch (e) {
      console.warn(`删除封面失败: ${(e as Error).message}`);
    }
    try {
      await this.thumb.remove(sourceId, item.path);
    } catch (e) {
      console.warn(`删除缩略图失败: ${(e as Error).message}`);
    }
    try {
      this.meta.remove(sourceId, item.path, item.size);
      this.meta.save();
    } catch (e) {
      console.warn(`删除元数据失败: ${(e as Error).message}`);
    }
    try {
      this.prefs.remove(sourceId, item.path);
      this.prefs.save();
    } catch (e) {
      console.warn(`删除播放偏好失败: ${(e as Error).message}`);
    }
    try {
      const loaded = this.recentIndex.load(sourceId);
      if (!loaded.corrupted) {
        this.recentIndex.save(sourceId,
          loaded.entries.filter((entry: RecentEntry) => entry.key !== key));
      }
    } catch (e) {
      console.warn(`更新最近索引失败: ${(e as Error).message}`);
    }
    this.library.invalidate(sourceId);
    this.bump();
  }

  async onRenamed(sourceId: string, oldItem: MediaItem, newPath: string,
    newName: string): Promise<void> {
    if (!this.configured) {
      return;
    }
    const oldKey = mediaKey(sourceId, oldItem.path);
    const newKey = mediaKey(sourceId, newPath);
    try {
      this.history.renamePath(sourceId, oldItem.path, newPath, newName);
      this.history.save();
    } catch (e) {
      console.warn(`迁移历史失败: ${(e as Error).message}`);
    }
    try {
      const oldProgressKey = await ProgressStore.keyOf(sourceId, oldItem.path, oldItem.size);
      const newProgressKey = await ProgressStore.keyOf(sourceId, newPath, oldItem.size);
      const record = this.progress.get(oldProgressKey);
      if (record !== undefined) {
        this.progress.remove(oldProgressKey);
        this.progress.put(newProgressKey, record);
        this.progress.save();
      }
    } catch (e) {
      console.warn(`迁移进度失败: ${(e as Error).message}`);
    }
    try {
      this.favorites.renamePath(sourceId, oldItem.path, newPath, newName);
      this.favorites.save();
    } catch (e) {
      console.warn(`迁移收藏失败: ${(e as Error).message}`);
    }
    this.queue.renamePath(sourceId, oldItem.path, newPath, newName);
    try {
      await this.cover.moveKey(oldKey, newKey);
    } catch (e) {
      console.warn(`迁移封面失败: ${(e as Error).message}`);
    }
    try {
      await this.thumb.remove(sourceId, oldItem.path);
    } catch (e) {
      console.warn(`清理旧缩略图失败: ${(e as Error).message}`);
    }
    try {
      const meta = this.meta.get(sourceId, oldItem.path, oldItem.size);
      if (meta !== undefined) {
        this.meta.remove(sourceId, oldItem.path, oldItem.size);
        this.meta.put(sourceId, newPath, oldItem.size, meta);
        this.meta.save();
      }
    } catch (e) {
      console.warn(`迁移元数据失败: ${(e as Error).message}`);
    }
    try {
      this.prefs.renamePath(sourceId, oldItem.path, newPath);
      this.prefs.save();
    } catch (e) {
      console.warn(`迁移播放偏好失败: ${(e as Error).message}`);
    }
    try {
      const loaded = this.recentIndex.load(sourceId);
      if (!loaded.corrupted) {
        for (const entry of loaded.entries) {
          if (entry.key === oldKey) {
            entry.key = newKey;
            entry.path = newPath;
            entry.name = newName;
          }
        }
        this.recentIndex.save(sourceId, loaded.entries);
      }
    } catch (e) {
      console.warn(`更新最近索引失败: ${(e as Error).message}`);
    }
    this.library.invalidate(sourceId);
    this.bump();
  }

  async removeSource(sourceId: string): Promise<void> {
    if (!this.configured) {
      return;
    }
    try {
      MediaSourceFactory.drop(sourceId);
    } catch (e) {
      console.warn(`删除来源: 释放媒体缓存失败: ${(e as Error).message}`);
    }
    try {
      await SmbClientFactory.drop(sourceId);
    } catch (e) {
      console.warn(`删除来源: 断开 SMB 会话失败: ${(e as Error).message}`);
    }
    try {
      await this.credentials.remove(sourceId);
    } catch (e) {
      console.warn(`删除来源: 删除凭据失败: ${(e as Error).message}`);
    }
    try {
      this.library.invalidate(sourceId);
    } catch (e) {
      console.warn(`删除来源: 清空目录缓存失败: ${(e as Error).message}`);
    }
    try {
      this.recentIndex.remove(sourceId);
    } catch (e) {
      console.warn(`删除来源: 删除最近索引失败: ${(e as Error).message}`);
    }
    try {
      this.cover.removeBySource(sourceId);
    } catch (e) {
      console.warn(`删除来源: 删除封面失败: ${(e as Error).message}`);
    }
    try {
      this.history.removeBySource(sourceId);
      this.history.save();
    } catch (e) {
      console.warn(`删除来源: 删除历史失败: ${(e as Error).message}`);
    }
    try {
      this.favorites.removeBySource(sourceId);
      this.favorites.save();
    } catch (e) {
      console.warn(`删除来源: 删除收藏失败: ${(e as Error).message}`);
    }
    this.queue.removeBySource(sourceId);
    try {
      this.meta.removeBySource(sourceId);
      this.meta.save();
    } catch (e) {
      console.warn(`删除来源: 删除元数据失败: ${(e as Error).message}`);
    }
    try {
      this.prefs.removeBySource(sourceId);
      this.prefs.save();
    } catch (e) {
      console.warn(`删除来源: 删除播放偏好失败: ${(e as Error).message}`);
    }
    try {
      this.sources.remove(sourceId);
    } catch (e) {
      console.warn(`删除来源: 写入来源列表失败: ${(e as Error).message}`);
    }
    const errors: string[] = AppStorage.get<string[]>('sourceErrors') ?? [];
    if (errors.includes(sourceId)) {
      AppStorage.setOrCreate('sourceErrors', errors.filter((id: string) => id !== sourceId));
    }
    this.sourcesChanged();
    this.bump();
  }

  private bump(): void {
    AppStorage.setOrCreate('libraryRefreshToken', Date.now());
    AppStorage.setOrCreate('coverRefreshToken', Date.now());
    AppStorage.setOrCreate('historyRefreshToken', Date.now());
    AppStorage.setOrCreate('favoritesRefreshToken', Date.now());
  }
}
