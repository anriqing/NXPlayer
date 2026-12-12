import atomicJsonFileTest from './AtomicJsonFile.test';
import hashTest from './Hash.test';
import localHttpServerTest from './LocalHttpServer.test';

export default function testsuite() {
  atomicJsonFileTest();
  hashTest();
  localHttpServerTest();
}
