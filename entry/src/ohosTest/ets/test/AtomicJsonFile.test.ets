import { describe, it, expect } from '@ohos/hypium';
import { fileIo as fs } from '@kit.CoreFileKit';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { AtomicJsonFile } from '../../../main/ets/utils/AtomicJsonFile';

interface TestData {
  a: number;
  b: string;
}

export default function atomicJsonFileTest() {
  describe('AtomicJsonFile', () => {
    it('roundTrip', 0, () => {
      const dir = `${abilityDelegatorRegistry.getAbilityDelegator().getAppContext().filesDir}/test_atomic`;
      AtomicJsonFile.ensureDir(dir);
      const path = `${dir}/data.json`;
      const data: TestData = { a: 1, b: 'x' };
      AtomicJsonFile.write(path, data);
      const fallback: Record<string, Object> = {};
      const obj = AtomicJsonFile.read<Record<string, Object>>(path, fallback);
      expect(obj['a']).assertEqual(1);
      expect(obj['b']).assertEqual('x');
      fs.unlinkSync(path);
    });
    it('fallbackOnMissing', 0, () => {
      const value = AtomicJsonFile.read<number>('/not/exist.json', 42);
      expect(value).assertEqual(42);
    });
  });
}
