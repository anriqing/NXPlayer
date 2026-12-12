import { describe, it, expect, beforeAll, afterAll } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { LocalSource } from '../../../main/ets/service/media/LocalSource';
import { Source } from '../../../main/ets/model/Types';

function cacheDir(): string {
  return abilityDelegatorRegistry.getAbilityDelegator().getAppContext().cacheDir;
}

export default function localFileOpsTest() {
  describe('LocalFileOps', () => {
    let root = '';
    let source: LocalSource;

    beforeAll(() => {
      root = `${cacheDir()}/file-ops-test`;
      try {
        fs.mkdirSync(root, true);
      } catch (e) {
        // Already exists from a previous run.
      }
      const item: Source = {
        id: 'test',
        type: 'local',
        label: 'test',
        localRootUri: root,
        enabled: true,
        createdAt: 0,
        lastScanAt: 0,
        baselineDone: false
      };
      source = new LocalSource(item);
    });

    afterAll(() => {
      try {
        if (fs.accessSync(root)) {
          fs.rmdirSync(root);
        }
      } catch (e) {
        // Best effort; the cache directory is scratch space.
      }
    });

    it('renameAndRemove', 0, async () => {
      const fd = fs.openSync(`${root}/a.mkv`, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
      fs.closeSync(fd);
      await source.rename('a.mkv', 'b.mkv');
      expect((await source.stat('b.mkv')).name).assertEqual('b.mkv');
      await source.remove('b.mkv');
      let failed = false;
      try {
        await source.stat('b.mkv');
      } catch (e) {
        failed = true;
      }
      expect(failed).assertTrue();
    });
  });
}
