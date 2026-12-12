import { i18n } from '@kit.LocalizationKit';

export interface PinyinText {
  pinyin: string;
  initials: string;
}

export function stripPinyin(raw: string): string {
  const ascii = raw.normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase();
  return ascii.replace(/[^a-z]/g, '');
}

export function initialsOf(raw: string): string {
  const ascii = raw.normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .toLowerCase();
  const parts = ascii.split(/[^a-z]+/).filter((part: string) => part !== '');
  if (parts.length <= 1) {
    const pinyin = stripPinyin(raw);
    return pinyin === '' ? '' : pinyin.substring(0, 1);
  }
  let out = '';
  for (const part of parts) {
    out += part.substring(0, 1);
  }
  return out;
}

// Wraps the system transliterator with an in-memory cache. If no Han-Latin
// transliteration is available, pinyin text is empty and callers fall back to
// substring/subsequence matching.
export class PinyinService {
  private static trans: i18n.Transliterator | undefined = undefined;
  private static checked: boolean = false;
  private static cache: Map<string, PinyinText> = new Map();

  static isSupported(): boolean {
    PinyinService.ensure();
    return PinyinService.trans !== undefined;
  }

  private static ensure(): void {
    if (PinyinService.checked) {
      return;
    }
    PinyinService.checked = true;
    try {
      const ids = i18n.Transliterator.getAvailableIDs();
      const candidates: string[] = ['Han-Latin', 'Any-Latin', 'Han-Latin; Latin-ASCII'];
      for (const id of candidates) {
        if (ids.includes(id)) {
          PinyinService.trans = i18n.Transliterator.getInstance(id);
          return;
        }
      }
    } catch (e) {
      console.warn(`拼音转写不可用: ${(e as Error).message}`);
    }
  }

  static transform(text: string): PinyinText {
    const cached = PinyinService.cache.get(text);
    if (cached !== undefined) {
      return cached;
    }
    PinyinService.ensure();
    let result: PinyinText = { pinyin: '', initials: '' };
    if (PinyinService.trans !== undefined) {
      try {
        const raw = PinyinService.trans.transform(text);
        result = { pinyin: stripPinyin(raw), initials: initialsOf(raw) };
      } catch (e) {
        result = { pinyin: '', initials: '' };
      }
    }
    if (PinyinService.cache.size > 5000) {
      PinyinService.cache.clear();
    }
    PinyinService.cache.set(text, result);
    return result;
  }
}
