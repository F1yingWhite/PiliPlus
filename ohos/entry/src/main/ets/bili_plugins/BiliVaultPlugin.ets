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
import lazy { asset } from '@kit.AssetStoreKit';
import lazy { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

const PREFIX: string = 'enc:v1:';
const KEY_ALIAS: string = 'com.piliplus.harmony.auth.v2.dek';
const KEY_LEN: number = 32;
const IV_LEN: number = 12;
const TAG_LEN: number = 16;

export class BiliVaultPlugin implements FlutterPlugin, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private cachedKey: Uint8Array | null = null;
  private keyInitPromise: Promise<Uint8Array | null> | null = null;
  private keyQueryPromise: Promise<KeyQueryResult> | null = null;
  private detached: boolean = false;
  private attachGen: number = 0;

  getUniqueClassName(): string {
    return 'BiliVaultPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.attachGen++;
    this.detached = false;
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), 'com.piliplus.harmony/vault');
    this.methodChannel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.attachGen++;
    this.detached = true;
    this.methodChannel?.setMethodCallHandler(null);
    this.methodChannel = null;
    this.keyInitPromise = null;
    this.keyQueryPromise = null;
    if (this.cachedKey !== null) {
      this.cachedKey.fill(0);
      this.cachedKey = null;
    }
  }

  private replySuccess(result: MethodResult, value: Object | null): void {
    if (this.detached) return;
    try {
      result.success(value);
    } catch (_) {}
  }

  private replyError(result: MethodResult, code: string, message: string): void {
    if (this.detached) return;
    try {
      result.error(code, message, null);
    } catch (_) {}
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method === 'seal') {
      const plaintext: string = typeof call.argument('plaintext') === 'string'
        ? call.argument('plaintext') as string
        : '';
      this.seal(plaintext).then((sealed: string | null): void => {
        if (sealed === null) {
          this.replyError(result, 'VAULT_SEAL_FAILED', 'Failed to seal secret with AssetStoreKit');
        } else {
          this.replySuccess(result, sealed);
        }
      }).catch((): void => {
        this.replyError(result, 'VAULT_SEAL_FAILED', 'Failed to seal secret with AssetStoreKit');
      });
      return;
    }
    if (call.method === 'unseal') {
      const stored: string = typeof call.argument('stored') === 'string'
        ? call.argument('stored') as string
        : '';
      this.unseal(stored)
        .then((plain: string): void => this.replySuccess(result, plain))
        .catch((): void => this.replySuccess(result, ''));
      return;
    }
    result.notImplemented();
  }

  private async seal(plaintext: string): Promise<string | null> {
    if (plaintext.length === 0) return '';
    const gen: number = this.attachGen;
    let plainBytes: Uint8Array | null = null;
    let keyBytes: Uint8Array | null = null;
    try {
      keyBytes = await this.loadOrCreateKey();
      if (keyBytes === null || this.detached || gen !== this.attachGen) return null;
      const encoder: util.TextEncoder = new util.TextEncoder();
      plainBytes = encoder.encodeInto(plaintext);
      const aadBytes: Uint8Array = encoder.encodeInto('bili_auth_v2');
      const iv: Uint8Array = cryptoFramework.createRandom().generateRandomSync(IV_LEN).data;
      if (iv.byteLength !== IV_LEN) return null;
      if (this.detached || gen !== this.attachGen) return null;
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
    } finally {
      if (keyBytes !== null) {
        keyBytes.fill(0);
      }
      if (plainBytes !== null) {
        plainBytes.fill(0);
      }
    }
  }

  private async unseal(stored: string): Promise<string> {
    if (stored.length === 0) return '';
    if (!stored.startsWith(PREFIX)) return stored;
    const gen: number = this.attachGen;
    let plain: Uint8Array | null = null;
    let keyBytes: Uint8Array | null = null;
    try {
      keyBytes = await this.loadKey();
      if (keyBytes === null || this.detached || gen !== this.attachGen) return '';
      const base64: util.Base64Helper = new util.Base64Helper();
      const packed: Uint8Array = base64.decodeSync(stored.substring(PREFIX.length));
      if (packed.byteLength < IV_LEN + TAG_LEN) return '';
      const iv: Uint8Array = packed.slice(0, IV_LEN);
      const ciphertext: Uint8Array = packed.slice(IV_LEN, packed.byteLength - TAG_LEN);
      const authTag: Uint8Array = packed.slice(packed.byteLength - TAG_LEN);
      const encoder: util.TextEncoder = new util.TextEncoder();
      const aadBytes: Uint8Array = encoder.encodeInto('bili_auth_v2');
      if (this.detached || gen !== this.attachGen) return '';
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
      plain = new Uint8Array(firstBytes.byteLength + tailBytes.byteLength);
      plain.set(firstBytes, 0);
      plain.set(tailBytes, firstBytes.byteLength);
      return util.TextDecoder.create('utf-8').decodeToString(plain);
    } catch (_) {
      return '';
    } finally {
      if (keyBytes !== null) {
        keyBytes.fill(0);
      }
      if (plain !== null) {
        plain.fill(0);
      }
    }
  }

  private aliasBytes(): Uint8Array {
    return new util.TextEncoder().encodeInto(KEY_ALIAS);
  }

  private async loadKey(): Promise<Uint8Array | null> {
    const gen: number = this.attachGen;
    if (this.detached || gen !== this.attachGen) return null;
    if (this.cachedKey !== null && this.cachedKey.byteLength === KEY_LEN) {
      return this.cachedKey.slice();
    }
    const pending: Promise<Uint8Array | null> | null = this.keyInitPromise;
    if (pending !== null) {
      const initKey: Uint8Array | null = await pending;
      if (this.detached || gen !== this.attachGen) return null;
      if (initKey !== null && initKey === this.cachedKey && initKey.byteLength === KEY_LEN) {
        return initKey.slice();
      }
    }
    const res: KeyQueryResult = await this.queryKey();
    if (
      this.detached ||
      gen !== this.attachGen ||
      res.key === null ||
      res.key !== this.cachedKey ||
      res.key.byteLength !== KEY_LEN
    ) {
      return null;
    }
    return res.key.slice();
  }

  private async queryKey(): Promise<KeyQueryResult> {
    const gen: number = this.attachGen;
    if (this.detached || gen !== this.attachGen) {
      return { key: null, notFound: false };
    }
    if (this.cachedKey !== null && this.cachedKey.byteLength === KEY_LEN) {
      return { key: this.cachedKey, notFound: false };
    }
    if (this.keyQueryPromise !== null) {
      const shared: KeyQueryResult = await this.keyQueryPromise;
      if (this.detached || gen !== this.attachGen) {
        return { key: null, notFound: false };
      }
      return shared;
    }
    const pending: Promise<KeyQueryResult> = this.queryKeySingleFlight(gen);
    this.keyQueryPromise = pending;
    try {
      const res: KeyQueryResult = await pending;
      if (this.detached || gen !== this.attachGen) {
        return { key: null, notFound: false };
      }
      return res;
    } finally {
      if (this.keyQueryPromise === pending) {
        this.keyQueryPromise = null;
      }
    }
  }

  private async queryKeySingleFlight(gen: number): Promise<KeyQueryResult> {
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, this.aliasBytes());
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const list: Array<asset.AssetMap> = await asset.query(query);
      if (list.length > 0) {
        const secret: asset.Value | undefined = list[0].get(asset.Tag.SECRET);
        if (secret instanceof Uint8Array) {
          try {
            if (secret.byteLength === KEY_LEN) {
              if (this.detached || gen !== this.attachGen) {
                return { key: null, notFound: false };
              }
              if (this.cachedKey !== null && this.cachedKey.byteLength === KEY_LEN) {
                return { key: this.cachedKey, notFound: false };
              }
              const copy: Uint8Array = secret.slice();
              this.cachedKey = copy;
              return { key: copy, notFound: false };
            }
          } finally {
            secret.fill(0);
          }
        }
        // Corrupted/unexpected secret length: do not treat as notFound (which
        // would collide with ConflictResolution.THROW_ERROR in loadOrCreateKey).
        return { key: null, notFound: false };
      }
      if (this.detached || gen !== this.attachGen) {
        return { key: null, notFound: false };
      }
      if (this.cachedKey !== null && this.cachedKey.byteLength === KEY_LEN) {
        return { key: this.cachedKey, notFound: false };
      }
      return { key: null, notFound: true };
    } catch (err) {
      if (this.detached || gen !== this.attachGen) {
        return { key: null, notFound: false };
      }
      const code: number = this.readErrorCode(err);
      return { key: null, notFound: code === 24000002 };
    }
  }

  private readErrorCode(err: Object | null | undefined): number {
    if (err === null || err === undefined || typeof err !== 'object') return 0;
    const errRec: Record<string, Object> = err as Record<string, Object>;
    return typeof errRec['code'] === 'number' ? errRec['code'] as number : 0;
  }

  private async loadOrCreateKey(): Promise<Uint8Array | null> {
    const gen: number = this.attachGen;
    if (this.detached || gen !== this.attachGen) return null;
    if (this.cachedKey !== null && this.cachedKey.byteLength === KEY_LEN) {
      return this.cachedKey.slice();
    }
    if (this.keyInitPromise !== null) {
      const sharedKey: Uint8Array | null = await this.keyInitPromise;
      if (
        this.detached ||
        gen !== this.attachGen ||
        sharedKey === null ||
        sharedKey !== this.cachedKey ||
        sharedKey.byteLength !== KEY_LEN
      ) {
        return null;
      }
      return sharedKey.slice();
    }
    const init: Promise<Uint8Array | null> = this.loadOrCreateKeySingleFlight();
    this.keyInitPromise = init;
    try {
      const keyBytes: Uint8Array | null = await init;
      if (
        this.detached ||
        gen !== this.attachGen ||
        keyBytes === null ||
        keyBytes !== this.cachedKey ||
        keyBytes.byteLength !== KEY_LEN
      ) {
        return null;
      }
      return keyBytes.slice();
    } finally {
      if (this.keyInitPromise === init) {
        this.keyInitPromise = null;
      }
    }
  }

  private async loadOrCreateKeySingleFlight(): Promise<Uint8Array | null> {
    const gen: number = this.attachGen;
    if (this.detached || gen !== this.attachGen) return null;
    const existing: KeyQueryResult = await this.queryKey();
    if (this.detached || gen !== this.attachGen) return null;
    if (existing.key !== null) return existing.key;
    if (!existing.notFound) return null;
    let key: Uint8Array | null = null;
    try {
      key = cryptoFramework.createRandom().generateRandomSync(KEY_LEN).data;
      if (key.byteLength !== KEY_LEN) return null;
      const attr: asset.AssetMap = new Map();
      attr.set(asset.Tag.ALIAS, this.aliasBytes());
      attr.set(asset.Tag.SECRET, key);
      attr.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
      attr.set(asset.Tag.AUTH_TYPE, asset.AuthType.NONE);
      attr.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.THROW_ERROR);
      await asset.add(attr);
      if (this.detached || gen !== this.attachGen) return null;
      const copy: Uint8Array = key.slice();
      this.cachedKey = copy;
      return copy;
    } catch (err) {
      if (this.detached || gen !== this.attachGen) return null;
      // If another caller/process raced asset.add (24000003 ALREADY_EXISTS), re-read once.
      if (this.readErrorCode(err) === 24000003) {
        const retry: KeyQueryResult = await this.queryKey();
        if (this.detached || gen !== this.attachGen) return null;
        return retry.key;
      }
      return null;
    } finally {
      if (key !== null) {
        key.fill(0);
      }
    }
  }
}

interface KeyQueryResult {
  key: Uint8Array | null;
  notFound: boolean;
}
