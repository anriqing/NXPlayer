import smokeTest from './FileType.smoke.test';
import fileTypeTest from './FileType.test';
import timeFormatTest from './TimeFormat.test';
import naturalCompareTest from './NaturalCompare.test';
import rangeParserTest from './RangeParser.test';
import readAheadCacheTest from './ReadAheadCache.test';
import pathJoinTest from './PathJoin.test';
import libraryStoreTest from './LibraryStore.test';
import progressRuleTest from './ProgressRule.test';
import recentAddedIndexTest from './RecentAddedIndex.test';
import scannerTest from './Scanner.test';
import containerProbeTest from './ContainerProbe.test';
import compatServiceTest from './CompatService.test';
import previewPlanTest from './PreviewPlan.test';
import mediaSortTest from './MediaSort.test';
import searchMatchTest from './SearchMatch.test';
import playbackQueueTest from './PlaybackQueue.test';

export default function testsuite() {
  smokeTest();
  fileTypeTest();
  timeFormatTest();
  naturalCompareTest();
  rangeParserTest();
  readAheadCacheTest();
  pathJoinTest();
  libraryStoreTest();
  progressRuleTest();
  recentAddedIndexTest();
  scannerTest();
  containerProbeTest();
  compatServiceTest();
  previewPlanTest();
  mediaSortTest();
  searchMatchTest();
  playbackQueueTest();
}
