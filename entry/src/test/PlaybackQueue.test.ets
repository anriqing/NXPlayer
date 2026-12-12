import { describe, it, expect } from '@ohos/hypium';
import { PlaybackQueue, QueueItem } from '../main/ets/service/play/PlaybackQueue';

function q(name: string): QueueItem {
  return { sourceId: 's', path: name, name: name, size: 1 };
}

export default function playbackQueueTest() {
  describe('PlaybackQueue', () => {
    it('setClampsAndNextStopsAtEnd', 0, () => {
      const queue = new PlaybackQueue();
      queue.set([q('a'), q('b')], 99);
      const current = queue.current();
      expect(current?.name).assertEqual('b');
      expect(queue.next() === undefined).assertTrue();
      expect(queue.hasNext()).assertFalse();
    });

    it('nextAndJump', 0, () => {
      const queue = new PlaybackQueue();
      queue.set([q('a'), q('b'), q('c')], 0);
      expect(queue.next()?.name).assertEqual('b');
      expect(queue.jump(2)?.name).assertEqual('c');
      expect(queue.jump(99) === undefined).assertTrue();
    });

    it('removeAdjustsIndex', 0, () => {
      const queue = new PlaybackQueue();
      queue.set([q('a'), q('b'), q('c')], 1);
      queue.remove(0);
      expect(queue.current()?.name).assertEqual('b');
      queue.remove(queue.currentIndex());
      expect(queue.current()?.name).assertEqual('c');
    });

    it('empty', 0, () => {
      const queue = new PlaybackQueue();
      expect(queue.current() === undefined).assertTrue();
      expect(queue.next() === undefined).assertTrue();
      expect(queue.list().length).assertEqual(0);
    });
  });
}
