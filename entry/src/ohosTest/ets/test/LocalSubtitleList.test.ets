import { describe, it, expect, beforeAll, afterAll } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { LocalSource } from '../../../main/ets/service/media/LocalSource';
import { Source } from '../../../main/ets/model/Types';

function cacheDir(): string {
  return abilityDelegatorRegistry.getAbilityDelegator().getAppContext().cacheDir;
}

export default function localSubtitleListTest() {
  describe('LocalSubtitleList', () => {
    let root = '';
    let source: LocalSource;

    beforeAll(() => {
      root = `${cacheDir()}/subtitle-list-test`;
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

    it('listsOnlySubtitleFilesSorted', 0, async () => {
      const files = ['a.srt', 'a.ass', 'a.txt', 'b.mkv', 'A.SRT'];
      for (const name of files) {
        const fd = fs.openSync(`${root}/${name}`, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);
        fs.closeSync(fd);
      }
      const names = await source.listSubtitleFiles('');
      expect(names.length).assertEqual(3);
      expect(names[0]).assertEqual('a.ass');
      const rest = ['a.srt', 'A.SRT'];
      for (let i = 1; i < names.length; i++) {
        const idx = rest.indexOf(names[i]);
        expect(idx >= 0).assertTrue();
        if (idx >= 0) {
          rest.splice(idx, 1);
        }
      }
      expect(rest.length).assertEqual(0);
    });
  });
}
