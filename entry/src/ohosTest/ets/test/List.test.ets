import atomicJsonFileTest from './AtomicJsonFile.test';
import hashTest from './Hash.test';

export default function testsuite() {
  atomicJsonFileTest();
  hashTest();
}
