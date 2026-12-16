import { describe, it, expect } from '@ohos/hypium';
import { isSubtitleFile, subtitleCandidates } from '../main/ets/utils/SubtitleMatch';

export default function subtitleMatchTest() {
  describe('SubtitleMatch', () => {
    it('detectsSubtitleFilesCaseInsensitively', 0, () => {
      expect(isSubtitleFile('Movie.SRT')).assertTrue();
      expect(isSubtitleFile('Movie.ass')).assertTrue();
      expect(isSubtitleFile('Movie.ssa')).assertTrue();
      expect(isSubtitleFile('Movie.vtt')).assertTrue();
      expect(isSubtitleFile('Movie.mkv')).assertFalse();
      expect(isSubtitleFile('Movie.txt')).assertFalse();
      expect(isSubtitleFile('srt')).assertFalse();
    });

    it('ordersExactThenChineseThenOtherPrefixMatches', 0, () => {
      const out = subtitleCandidates('Movie.mkv', [
        'Movie.en.srt', 'Movie.srt', 'Movie.zh.srt',
        'Movie2.srt', 'Other.srt', 'Movie.chs.ass'
      ]);
      expect(out.length).assertEqual(4);
      expect(out[0]).assertEqual('Movie.srt');
      expect(out[1]).assertEqual('Movie.chs.ass');
      expect(out[2]).assertEqual('Movie.zh.srt');
      expect(out[3]).assertEqual('Movie.en.srt');
    });

    it('matchesCaseInsensitiveAndBoundarySeparatorVariants', 0, () => {
      const dot = subtitleCandidates('My.Movie.mkv', ['my_movie.srt']);
      expect(dot.length).assertEqual(0);

      const space = subtitleCandidates('Movie.mkv', ['movie en.srt', 'Movie-zh.srt']);
      expect(space.length).assertEqual(2);
      expect(space[0]).assertEqual('Movie-zh.srt');
      expect(space[1]).assertEqual('movie en.srt');

      const boundary = subtitleCandidates('My Movie.mkv', ['my movie.en.srt', 'MY MOVIE_zh.srt']);
      expect(boundary.length).assertEqual(2);
      expect(boundary[0]).assertEqual('MY MOVIE_zh.srt');
      expect(boundary[1]).assertEqual('my movie.en.srt');
    });

    it('onlyExactLowercaseBaseIsGroupedExact', 0, () => {
      const out = subtitleCandidates('Movie.mkv', [
        'Movie..srt', '.Movie.srt', 'Movie .srt', 'Movie.srt', 'Movie_.srt'
      ]);
      expect(out.length).assertEqual(4);
      expect(out[0]).assertEqual('Movie.srt');
      expect(out[1]).assertEqual('Movie .srt');
      expect(out[2]).assertEqual('Movie..srt');
      expect(out[3]).assertEqual('Movie_.srt');
    });

    it('rejectsUnrelatedPrefixes', 0, () => {
      const out = subtitleCandidates('Movie.mkv', ['Movie2.srt', 'Moviex.ass', 'Other.srt']);
      expect(out.length).assertEqual(0);
    });

    it('filtersOutNonSubtitleFiles', 0, () => {
      const out = subtitleCandidates('Movie.mkv', [
        'Movie.srt', 'Movie.nfo', 'Movie.mkv', 'Movie.jpg', 'Movie.txt'
      ]);
      expect(out.length).assertEqual(1);
      expect(out[0]).assertEqual('Movie.srt');
    });
  });
}
