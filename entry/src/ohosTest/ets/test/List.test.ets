import atomicJsonFileTest from './AtomicJsonFile.test';
import frameExtractorTest from './FrameExtractor.test';
import hashTest from './Hash.test';
import localHttpServerTest from './LocalHttpServer.test';
import smbExtractorTest from './SmbExtractor.test';
import smbSpikeTest from './SmbSpike.test';
import sourceStoreTest from './SourceStore.test';
import localFileOpsTest from './LocalFileOps.test';
import searchDeviceTest from './SearchDevice.test';
import subtitlePrefsStoreTest from './SubtitlePrefsStore.test';
import localSubtitleListTest from './LocalSubtitleList.test';
import subtitleCodecTest from './SubtitleCodec.test';

export default function testsuite() {
  atomicJsonFileTest();
  frameExtractorTest();
  hashTest();
  localHttpServerTest();
  smbExtractorTest();
  smbSpikeTest();
  sourceStoreTest();
  localFileOpsTest();
  searchDeviceTest();
  subtitlePrefsStoreTest();
  localSubtitleListTest();
  subtitleCodecTest();
}
