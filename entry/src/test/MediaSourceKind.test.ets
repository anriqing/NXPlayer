import { describe, it, expect } from '@ohos/hypium';
import { LocalSource } from '../main/ets/service/media/LocalSource';
import { Source } from '../main/ets/model/Types';

export default function mediaSourceKindTest() {
  describe('MediaSourceKind', () => {
    it('localSourceReportsLocal', 0, () => {
      const source: Source = {
        id: 's', type: 'local', label: 's', localRootUri: 'file://docs',
        enabled: true, createdAt: 0, lastScanAt: 0, baselineDone: false
      };
      const local = new LocalSource(source);
      expect(local.sourceKind()).assertEqual('local');
    });
  });
}
