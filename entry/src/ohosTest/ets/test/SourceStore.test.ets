import { describe, it, expect, beforeEach } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { SourceStore } from '../../../main/ets/service/library/SourceStore';

function filesDir(): string {
  return abilityDelegatorRegistry.getAbilityDelegator().getAppContext().filesDir;
}

function resetDir(dir: string): void {
  try {
    if (fs.accessSync(dir)) {
      fs.rmdirSync(dir);
    }
  } catch (e) {
    // Best effort: a missing or partially removed directory is fine; the
    // store recreates it on save and starts from an empty list either way.
  }
}

export default function sourceStoreTest() {
  describe('SourceStore', () => {
    beforeEach(() => {
      resetDir(`${filesDir()}/test_sources`);
      resetDir(`${filesDir()}/test_sources2`);
    });
    it('addAndList', 0, async () => {
      const dir = `${filesDir()}/test_sources`;
      const store = new SourceStore(`${dir}/sources.json`);
      store.load();
      const s = await store.addLocal('影片', 'file://docs/1');
      expect(store.list().length).assertEqual(1);
      expect(store.get(s.id)?.label).assertEqual('影片');
    });
    it('stableLocalId', 0, async () => {
      const dir = `${filesDir()}/test_sources2`;
      const a = new SourceStore(`${dir}/sources.json`);
      a.load();
      const s1 = await a.addLocal('A', 'file://docs/same');
      const b = new SourceStore(`${dir}/sources.json`);
      b.load();
      const s2 = await b.addLocal('B', 'file://docs/same');
      expect(s1.id).assertEqual(s2.id);
    });
  });
}
