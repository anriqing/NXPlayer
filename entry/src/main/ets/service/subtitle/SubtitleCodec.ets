import { util } from '@kit.ArkTS';
import { detectSubtitleEncoding } from '../../utils/SubtitleParser';

// Decodes raw subtitle file bytes using the detected encoding. Device-only
// because util.TextDecoder is an @kit.ArkTS API unavailable to local tests.
export function decodeSubtitle(bytes: ArrayBuffer): string {
  const raw = new Uint8Array(bytes);
  const encoding = detectSubtitleEncoding(raw);
  let decoder: util.TextDecoder;
  try {
    decoder = util.TextDecoder.create(encoding, { fatal: false });
  } catch (e) {
    throw new Error('无法识别字幕编码');
  }
  let text = decoder.decodeToString(raw);
  if (text.length > 0 && text.charCodeAt(0) === 0xFEFF) {
    text = text.substring(1);
  }
  return text;
}
