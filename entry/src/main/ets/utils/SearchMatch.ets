import { MediaItem, RecentEntry } from '../model/Types';
import { FileType } from './FileType';
import { PinyinService, PinyinText } from './PinyinService';
import { mediaKey } from '../common/MediaKeys';

export interface SearchHit {
  sourceId: string;
  path: string;
  name: string;
  size: number;
  mtime: number;
  durationMs: number;
  playable: boolean;
  score: number;
}

export interface SearchFilters {
  types: string[];
  durations: string[];
  date: string;
  sourceIds: string[];
  onlyPlayable: boolean;
}

export interface SearchOptions {
  onlyPlayable: boolean;
  limit: number;
  filters?: SearchFilters;
}

function isSubsequence(token: string, text: string): boolean {
  let index = 0;
  for (let i = 0; i < text.length && index < token.length; i++) {
    if (text[i] === token[index]) {
      index += 1;
    }
  }
  return index === token.length;
}

function tokenScore(token: string, name: string, path: string,
  pinyin: string, initials: string): number {
  if (name === token) {
    return 100;
  }
  if (name.startsWith(token)) {
    return 80;
  }
  if (name.includes(token)) {
    return 60;
  }
  if (initials !== '' && initials.startsWith(token)) {
    return 55;
  }
  if (pinyin !== '' && pinyin.startsWith(token)) {
    return 50;
  }
  if (initials !== '' && initials.includes(token)) {
    return 45;
  }
  if (pinyin !== '' && pinyin.includes(token)) {
    return 40;
  }
  if (isSubsequence(token, name)) {
    return 30;
  }
  if (path.includes(token)) {
    return 20;
  }
  return 0;
}

export function matchesText(name: string, path: string, query: string,
  pinyin: string, initials: string): boolean {
  const tokens = query.trim().toLowerCase().split(/\s+/).filter((t: string) => t !== '');
  for (const token of tokens) {
    if (tokenScore(token, name.toLowerCase(), path.toLowerCase(), pinyin, initials) === 0) {
      return false;
    }
  }
  return true;
}

export function matchesMediaItem(item: MediaItem, query: string): boolean {
  if (query.trim() === '') {
    return true;
  }
  const text = PinyinService.transform(item.name);
  return matchesText(item.name, item.path, query, text.pinyin, text.initials);
}

function typeGroup(name: string): string {
  const ext = FileType.ext(name);
  if (ext === 'mp4' || ext === 'm4v' || ext === 'mov') {
    return 'mp4';
  }
  if (ext === 'mkv') {
    return 'mkv';
  }
  if (ext === 'ts' || ext === 'm2ts') {
    return 'ts';
  }
  return 'other';
}

function durationBucket(durationMs: number): string {
  if (durationMs <= 0) {
    return 'unknown';
  }
  const minutes = durationMs / 60000;
  if (minutes < 10) {
    return '<10';
  }
  if (minutes <= 30) {
    return '10-30';
  }
  return minutes <= 60 ? '30-60' : '>60';
}

function passDate(ts: number, date: string, now: number): boolean {
  if (date === 'any') {
    return true;
  }
  if (date === 'today') {
    const a = new Date(ts);
    const b = new Date(now);
    return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() &&
      a.getDate() === b.getDate();
  }
  const age = now - ts;
  if (date === '7d') {
    return age <= 7 * 86400000;
  }
  if (date === '30d') {
    return age <= 30 * 86400000;
  }
  if (date === '1y') {
    return age <= 365 * 86400000;
  }
  return true;
}

function passFilters(entry: RecentEntry, filters: SearchFilters, playable: boolean,
  now: number): boolean {
  if (filters.onlyPlayable && !playable) {
    return false;
  }
  if (filters.sourceIds.length > 0 && !filters.sourceIds.includes(entry.sourceId)) {
    return false;
  }
  if (filters.types.length > 0 && !filters.types.includes(typeGroup(entry.name))) {
    return false;
  }
  if (filters.durations.length > 0 &&
    !filters.durations.includes(durationBucket(entry.durationMs ?? 0))) {
    return false;
  }
  return passDate(entry.modified ?? entry.firstSeen, filters.date, now);
}

export function matchEntries(entries: RecentEntry[], query: string,
  options: SearchOptions, text?: Map<string, PinyinText>): SearchHit[] {
  const tokens = query.trim().toLowerCase().split(/\s+/).filter((t: string) => t !== '');
  const filters = options.filters;
  const now = Date.now();
  const hits: SearchHit[] = [];
  for (const entry of entries) {
    if (entry.missing === true || entry.hidden === true) {
      continue;
    }
    const name = entry.name.toLowerCase();
    const path = entry.path.toLowerCase();
    const pinyinText = text === undefined
      ? undefined : text.get(mediaKey(entry.sourceId, entry.path));
    const pinyin = pinyinText === undefined ? '' : pinyinText.pinyin;
    const initials = pinyinText === undefined ? '' : pinyinText.initials;
    let score = 0;
    let matched = true;
    for (const token of tokens) {
      const part = tokenScore(token, name, path, pinyin, initials);
      if (part === 0) {
        matched = false;
        break;
      }
      score += part;
    }
    if (!matched) {
      continue;
    }
    const playable = FileType.isPlayable(entry.name);
    if (options.onlyPlayable && !playable) {
      continue;
    }
    if (filters !== undefined && !passFilters(entry, filters, playable, now)) {
      continue;
    }
    hits.push({
      sourceId: entry.sourceId,
      path: entry.path,
      name: entry.name,
      size: entry.size,
      mtime: entry.modified ?? entry.firstSeen,
      durationMs: entry.durationMs ?? 0,
      playable: playable,
      score: score
    });
  }
  hits.sort((a: SearchHit, b: SearchHit) => {
    if (b.score !== a.score) {
      return b.score - a.score;
    }
    return b.mtime - a.mtime;
  });
  return hits.slice(0, options.limit);
}
