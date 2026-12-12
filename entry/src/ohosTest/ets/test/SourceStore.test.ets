import { describe, it, expect } from '@ohos/hypium';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { SourceStore } from '../../../main/ets/service/library/SourceStore';

function filesDir(): string {
  return abilityDelegatorRegistry.getAbilityDelegator().getAppContext().filesDir;
}

export default function sourceStoreTest() {
  describe('SourceStore', () => {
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
