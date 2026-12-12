import smokeTest from './FileType.smoke.test';
import fileTypeTest from './FileType.test';
import timeFormatTest from './TimeFormat.test';
import naturalCompareTest from './NaturalCompare.test';

export default function testsuite() {
  smokeTest();
  fileTypeTest();
  timeFormatTest();
  naturalCompareTest();
}
