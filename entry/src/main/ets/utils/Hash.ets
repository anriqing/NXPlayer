import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

async function digestHex(algorithm: string, text: string): Promise<string> {
  const md = cryptoFramework.createMd(algorithm);
  const encoder = new util.TextEncoder();
  await md.update({ data: encoder.encodeInto(text) });
  const blob = await md.digest();
  const bytes = blob.data;
  let hex = '';
  for (let i = 0; i < bytes.length; i++) {
    const b = bytes[i];
    hex += b < 16 ? `0${b.toString(16)}` : b.toString(16);
  }
  return hex;
}

export async function sha1Hex(text: string): Promise<string> {
  return digestHex('SHA1', text);
}

export async function sha256Hex(text: string): Promise<string> {
  return digestHex('SHA256', text);
}
