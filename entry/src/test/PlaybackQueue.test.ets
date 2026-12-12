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

    it('previousStopsAtIndexZero', 0, () => {
      const queue = new PlaybackQueue();
      queue.set([q('a'), q('b')], 1);
      expect(queue.previous()?.name).assertEqual('a');
      expect(queue.previous() === undefined).assertTrue();
    });

    it('snapshotRestore', 0, () => {
      const queue = new PlaybackQueue();
      queue.set([q('a'), q('b'), q('c')], 1);
      const snap = queue.snapshot();
      const restored = new PlaybackQueue();
      restored.restore(snap);
      expect(restored.current()?.name).assertEqual('b');
      expect(restored.currentIndex()).assertEqual(1);
    });

    it('moveKeepsCurrent', 0, () => {
      const queue = new PlaybackQueue();
      queue.set([q('a'), q('b'), q('c')], 1);
      queue.move(1, 0);
      expect(queue.list().map((i: QueueItem) => i.name)).assertDeepEquals(['b', 'a', 'c']);
      expect(queue.current()?.name).assertEqual('b');
      expect(queue.currentIndex()).assertEqual(0);
    });

    it('removeBySourceAndPath', 0, () => {
      const queue = new PlaybackQueue();
      queue.set([
        { sourceId: 's', path: 'a', name: 'a', size: 1 },
        { sourceId: 't', path: 'b', name: 'b', size: 1 }
      ], 0);
      queue.removeBySource('t');
      expect(queue.list().length).assertEqual(1);
      queue.removePath('s', 'a');
      expect(queue.list().length).assertEqual(0);
    });
  });
}
