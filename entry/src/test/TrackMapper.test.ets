import { describe, it, expect } from '@ohos/hypium';
import {
  TrackDescription,
  TrackOption,
  MediaTracks,
  mapTracks,
  codecLabel,
  restorableAudioTrack
} from '../main/ets/service/play/TrackMapper';

function desc(entries: TrackDescription): TrackDescription {
  return entries;
}

export default function trackMapperTest() {
  describe('TrackMapper', () => {
    it('mapsAudioAndSubtitleSkipsVideo', 0, () => {
      const descriptions: TrackDescription[] = [
        desc({
          'track_index': 0,
          'track_type': 0,
          'codec_mime': 'audio/mp4a-latm',
          'language': 'zh',
          'track_name': '中文音轨',
          'channel_count': 2,
          'sample_rate': 48000
        }),
        desc({
          'track_index': 1,
          'track_type': 1,
          'codec_mime': 'video/avc',
          'language': 'und',
          'track_name': 'Video'
        }),
        desc({
          'track_index': 2,
          'track_type': 0,
          'codec_mime': 'audio/ac-3',
          'language': 'en',
          'track_name': '',
          'channel_count': 6,
          'sample_rate': 44100
        }),
        desc({
          'track_index': 3,
          'track_type': 2,
          'codec_mime': 'application/ttml+xml',
          'language': 'zh',
          'track_name': '中文字幕'
        })
      ];
      const tracks = mapTracks(descriptions, [2]);
      expect(tracks.audio.length).assertEqual(2);
      expect(tracks.subtitles.length).assertEqual(1);

      const first = tracks.audio[0];
      expect(first.index).assertEqual(0);
      expect(first.kind).assertEqual('audio');
      expect(first.mime).assertEqual('audio/mp4a-latm');
      expect(first.language).assertEqual('zh');
      expect(first.name).assertEqual('中文音轨');
      expect(first.channels).assertEqual(2);
      expect(first.sampleRate).assertEqual(48000);
      expect(first.selected).assertFalse();

      const second = tracks.audio[1];
      expect(second.index).assertEqual(2);
      expect(second.kind).assertEqual('audio');
      expect(second.mime).assertEqual('audio/ac-3');
      expect(second.language).assertEqual('en');
      expect(second.name).assertEqual('en');
      expect(second.channels).assertEqual(6);
      expect(second.sampleRate).assertEqual(44100);
      expect(second.selected).assertTrue();

      const sub = tracks.subtitles[0];
      expect(sub.index).assertEqual(3);
      expect(sub.kind).assertEqual('subtitle');
      expect(sub.mime).assertEqual('application/ttml+xml');
      expect(sub.language).assertEqual('zh');
      expect(sub.name).assertEqual('中文字幕');
      expect(sub.selected).assertFalse();
    });

    it('fallsBackToFallbackNames', 0, () => {
      const descriptions: TrackDescription[] = [
        desc({
          'track_index': 0,
          'track_type': 0,
          'codec_mime': 'audio/opus',
          'language': '',
          'track_name': ''
        }),
        desc({
          'track_index': 1,
          'track_type': 0,
          'codec_mime': 'audio/opus',
          'language': 'ja',
          'track_name': ''
        }),
        desc({
          'track_index': 2,
          'track_type': 2,
          'codec_mime': 'text/vtt',
          'language': '',
          'track_name': ''
        })
      ];
      const tracks = mapTracks(descriptions, []);
      expect(tracks.audio[0].name).assertEqual('音轨 1');
      expect(tracks.audio[1].name).assertEqual('ja');
      expect(tracks.subtitles[0].name).assertEqual('字幕 1');
      expect(tracks.audio[0].selected).assertFalse();
    });

    it('toleratesUnknownSelectedIndexes', 0, () => {
      const descriptions: TrackDescription[] = [
        desc({
          'track_index': 0,
          'track_type': 0,
          'codec_mime': 'audio/mp4a-latm',
          'language': 'zh',
          'track_name': 'A'
        })
      ];
      const tracks = mapTracks(descriptions, [99, 0]);
      expect(tracks.audio.length).assertEqual(1);
      expect(tracks.audio[0].selected).assertTrue();
    });

    it('labelsCodecs', 0, () => {
      expect(codecLabel('audio/mp4a-latm')).assertEqual('AAC');
      expect(codecLabel('audio/ac-3')).assertEqual('AC3');
      expect(codecLabel('audio/eac3')).assertEqual('EAC3');
      expect(codecLabel('audio/opus')).assertEqual('OPUS');
      expect(codecLabel('audio/flac')).assertEqual('FLAC');
      expect(codecLabel('audio/dts')).assertEqual('DTS');
      expect(codecLabel('audio/xyz')).assertEqual('XYZ');
      expect(codecLabel('')).assertEqual('');
    });

    it('restoresAudioTrackOnlyWhenValid', 0, () => {
      const twoTracks: MediaTracks = mapTracks([
        desc({
          'track_index': 0,
          'track_type': 0,
          'codec_mime': 'audio/mp4a-latm',
          'language': 'zh',
          'track_name': '中文'
        }),
        desc({
          'track_index': 1,
          'track_type': 0,
          'codec_mime': 'audio/ac-3',
          'language': 'en',
          'track_name': 'English'
        })
      ], [0]);
      const singleTrack: MediaTracks = mapTracks([
        desc({
          'track_index': 0,
          'track_type': 0,
          'codec_mime': 'audio/mp4a-latm',
          'language': 'zh',
          'track_name': '中文'
        })
      ], [0]);

      expect(restorableAudioTrack(undefined, twoTracks)).assertUndefined();
      expect(restorableAudioTrack({ trackIndex: 1 }, singleTrack)).assertUndefined();
      expect(restorableAudioTrack({ trackIndex: 7, name: 'English' }, twoTracks)).assertUndefined();
      expect(restorableAudioTrack({ trackIndex: 1, name: '中文', language: 'zh' }, twoTracks)).assertUndefined();
      expect(restorableAudioTrack({ trackIndex: 1 }, twoTracks)).assertEqual(1);
      expect(restorableAudioTrack({ trackIndex: 1, name: 'English' }, twoTracks)).assertEqual(1);
      expect(restorableAudioTrack({ trackIndex: 1, language: 'en' }, twoTracks)).assertEqual(1);
      expect(restorableAudioTrack({ trackIndex: 1, name: 'English', language: 'en' }, twoTracks)).assertEqual(1);
    });
  });
}
