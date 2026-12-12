import atomicJsonFileTest from './AtomicJsonFile.test';
import hashTest from './Hash.test';
import localHttpServerTest from './LocalHttpServer.test';
import smbSpikeTest from './SmbSpike.test';
import sourceStoreTest from './SourceStore.test';

export default function testsuite() {
  atomicJsonFileTest();
  hashTest();
  localHttpServerTest();
  smbSpikeTest();
  sourceStoreTest();
}
