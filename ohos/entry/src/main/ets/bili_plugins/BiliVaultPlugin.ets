import {
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult,
} from '@ohos/flutter_ohos';
import {
  FlutterPlugin,
  FlutterPluginBinding,
} from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/FlutterPlugin';
import { asset } from '@kit.AssetStoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

const PREFIX: string = 'enc:v1:';
const KEY_ALIAS: string = 'com.piliplus.harmony.auth.v2.dek';
const KEY_LEN: number = 32;
const IV_LEN: number = 12;
const TAG_LEN: number = 16;

export class BiliVaultPlugin implements FlutterPlugin, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private cachedKey: Uint8Array | null = null;

  getUniqueClassName(): string {
    return 'BiliVaultPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/vault');
    this.methodChannel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.methodChannel?.setMethodCallHandler(null);
    this.methodChannel = null;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method === 'seal') {
      const plaintext: string = typeof call.argument('plaintext') === 'string'
        ? call.argument('plaintext') as string
        : '';
      const sealed: string | null = this.seal(plaintext);
      if (sealed === null) {
        result.error('VAULT_SEAL_FAILED', 'Failed to seal secret with AssetStoreKit', null);
      } else {
        result.success(sealed);
      }
      return;
    }
    if (call.method === 'unseal') {
      const stored: string = typeof call.argument('stored') === 'string'
        ? call.argument('stored') as string
        : '';
      result.success(this.unseal(stored));
      return;
    }
    result.notImplemented();
  }

  private seal(plaintext: string): string | null {
    if (plaintext.length === 0) return '';
    try {
      const keyBytes: Uint8Array | null = this.loadOrCreateKey();
      if (keyBytes === null) return null;
      const encoder: util.TextEncoder = new util.TextEncoder();
      const plainBytes: Uint8Array = encoder.encodeInto(plaintext);
      const aadBytes: Uint8Array = encoder.encodeInto('bili_auth_v2');
      const iv: Uint8Array = cryptoFramework.createRandom().generateRandomSync(IV_LEN).data;
      if (iv.byteLength !== IV_LEN) return null;
      const symKey: cryptoFramework.SymKey = cryptoFramework.createSymKeyGenerator('AES256')
        .convertKeySync({ data: keyBytes });
      const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher('AES256|GCM|PKCS7');
      const spec: cryptoFramework.GcmParamsSpec = {
        algName: 'GcmParamsSpec',
        iv: { data: iv },
        aad: { data: aadBytes },
        authTag: { data: new Uint8Array(TAG_LEN) },
      };
      cipher.initSync(cryptoFramework.CryptoMode.ENCRYPT_MODE, symKey, spec);
      const cipherPart: cryptoFramework.DataBlob = cipher.updateSync({ data: plainBytes });
      const finalPart: cryptoFramework.DataBlob = cipher.doFinalSync(null);
      const headBody: Uint8Array = cipherPart?.data ?? new Uint8Array(0);
      const finalBytes: Uint8Array = finalPart?.data ?? new Uint8Array(0);
      const combined: Uint8Array = new Uint8Array(headBody.byteLength + finalBytes.byteLength);
      combined.set(headBody, 0);
      combined.set(finalBytes, headBody.byteLength);
      if (combined.byteLength < TAG_LEN) return null;
      const packed: Uint8Array = new Uint8Array(IV_LEN + combined.byteLength);
      packed.set(iv, 0);
      packed.set(combined, IV_LEN);
      const base64: util.Base64Helper = new util.Base64Helper();
      return PREFIX + base64.encodeToStringSync(packed);
    } catch (_) {
      return null;
    }
  }

  private unseal(stored: string): string {
    if (stored.length === 0) return '';
    if (!stored.startsWith(PREFIX)) return stored;
    try {
      const keyBytes: Uint8Array | null = this.loadKey();
      if (keyBytes === null) return '';
      const base64: util.Base64Helper = new util.Base64Helper();
      const packed: Uint8Array = base64.decodeSync(stored.substring(PREFIX.length));
      if (packed.byteLength < IV_LEN + TAG_LEN) return '';
      const iv: Uint8Array = packed.slice(0, IV_LEN);
      const ciphertext: Uint8Array = packed.slice(IV_LEN, packed.byteLength - TAG_LEN);
      const authTag: Uint8Array = packed.slice(packed.byteLength - TAG_LEN);
      const encoder: util.TextEncoder = new util.TextEncoder();
      const aadBytes: Uint8Array = encoder.encodeInto('bili_auth_v2');
      const symKey: cryptoFramework.SymKey = cryptoFramework.createSymKeyGenerator('AES256')
        .convertKeySync({ data: keyBytes });
      const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher('AES256|GCM|PKCS7');
      const spec: cryptoFramework.GcmParamsSpec = {
        algName: 'GcmParamsSpec',
        iv: { data: iv },
        aad: { data: aadBytes },
        authTag: { data: authTag },
      };
      cipher.initSync(cryptoFramework.CryptoMode.DECRYPT_MODE, symKey, spec);
      const first: cryptoFramework.DataBlob = ciphertext.byteLength > 0
        ? cipher.updateSync({ data: ciphertext })
        : { data: new Uint8Array(0) };
      const tail: cryptoFramework.DataBlob = cipher.doFinalSync(null);
      const firstBytes: Uint8Array = first?.data ?? new Uint8Array(0);
      const tailBytes: Uint8Array = tail?.data ?? new Uint8Array(0);
      const plain: Uint8Array = new Uint8Array(firstBytes.byteLength + tailBytes.byteLength);
      plain.set(firstBytes, 0);
      plain.set(tailBytes, firstBytes.byteLength);
      return util.TextDecoder.create('utf-8').decodeToString(plain);
    } catch (_) {
      return '';
    }
  }

  private aliasBytes(): Uint8Array {
    return new util.TextEncoder().encodeInto(KEY_ALIAS);
  }

  private loadKey(): Uint8Array | null {
    const res: KeyQueryResult = this.queryKey();
    return res.key;
  }

  private queryKey(): KeyQueryResult {
    if (this.cachedKey !== null && this.cachedKey.byteLength === KEY_LEN) {
      return { key: this.cachedKey, notFound: false };
    }
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, this.aliasBytes());
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const list: Array<asset.AssetMap> = asset.querySync(query);
      if (list.length > 0) {
        const secret: asset.Value | undefined = list[0].get(asset.Tag.SECRET);
        if (secret instanceof Uint8Array && secret.byteLength === KEY_LEN) {
          this.cachedKey = secret.slice();
          return { key: this.cachedKey, notFound: false };
        }
      }
      return { key: null, notFound: true };
    } catch (err) {
      const errRec: Record<string, Object> = err as Record<string, Object>;
      const code: number = typeof errRec['code'] === 'number' ? errRec['code'] as number : 0;
      return { key: null, notFound: code === 24000002 };
    }
  }

  private loadOrCreateKey(): Uint8Array | null {
    const existing: KeyQueryResult = this.queryKey();
    if (existing.key !== null) return existing.key;
    if (!existing.notFound) return null;
    try {
      const key: Uint8Array = cryptoFramework.createRandom().generateRandomSync(KEY_LEN).data;
      if (key.byteLength !== KEY_LEN) return null;
      const attr: asset.AssetMap = new Map();
      attr.set(asset.Tag.ALIAS, this.aliasBytes());
      attr.set(asset.Tag.SECRET, key);
      attr.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attr.set(asset.Tag.AUTH_TYPE, asset.AuthType.NONE);
      attr.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.THROW_ERROR);
      asset.addSync(attr);
      this.cachedKey = key.slice();
      return this.cachedKey;
    } catch (_) {
      return null;
    }
  }
}

interface KeyQueryResult {
  key: Uint8Array | null;
  notFound: boolean;
}
