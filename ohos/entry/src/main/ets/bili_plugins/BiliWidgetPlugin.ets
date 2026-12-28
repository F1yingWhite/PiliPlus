import {
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult,
} from '@ohos/flutter_ohos';
import AbilityAware from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/ability/AbilityAware';
import { AbilityPluginBinding } from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/ability/AbilityPluginBinding';
import {
  FlutterPlugin,
  FlutterPluginBinding,
} from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/FlutterPlugin';
import { common } from '@kit.AbilityKit';
import {
  FollowCardRoute,
  FollowUpdatesSnapshot,
  FollowUpdateVideo,
  PENDING_FOLLOW_ROUTE,
} from '../widget/FollowUpdatesData';
import { FollowUpdatesPublisher } from '../widget/FollowUpdatesPublisher';

const CHANNEL_NAME: string = 'com.piliplus.harmony/widget';
const MAX_WIDGET_ITEMS: number = 2;

export class BiliWidgetPlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private methodChannel: MethodChannel | null = null;
  private abilityContext: common.UIAbilityContext | null = null;
  private pendingRoute: FollowCardRoute | null = null;

  getUniqueClassName(): string {
    return 'BiliWidgetPlugin';
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.methodChannel = new MethodChannel(binding.getBinaryMessenger(), CHANNEL_NAME);
    this.methodChannel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(_binding: FlutterPluginBinding): void {
    this.methodChannel?.setMethodCallHandler(null);
    this.methodChannel = null;
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityContext = binding.getAbility().context;
  }

  onDetachedFromAbility(): void {
    this.abilityContext = null;
  }

  dispatchCardRoute(route: FollowCardRoute): void {
    this.pendingRoute = route;
    AppStorage.setOrCreate<FollowCardRoute>(PENDING_FOLLOW_ROUTE, route);
    if (this.methodChannel !== null) {
      const payload: Record<string, Object> = {
        'action': route.action,
        'bvid': route.bvid,
        'aid': route.aid,
      };
      try {
        this.methodChannel.invokeMethod('onWidgetRoute', payload);
      } catch (_) {}
    }
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method === 'publishFollowUpdates') {
      const ctx: common.UIAbilityContext | null = this.abilityContext;
      if (ctx === null) {
        result.success(false);
        return;
      }
      const rawLoggedIn: Object | undefined = call.argument('loggedIn');
      const loggedIn: boolean = rawLoggedIn !== false;
      const rawUpdatedAt: Object | undefined = call.argument('updatedAt');
      const updatedAt: number = typeof rawUpdatedAt === 'number' && Number.isFinite(rawUpdatedAt)
        ? Math.floor(rawUpdatedAt)
        : Date.now();
      const rawItems: Object | undefined = call.argument('items');
      const items: Array<FollowUpdateVideo> = this.parseItems(rawItems);
      const snapshot: FollowUpdatesSnapshot = {
        loggedIn: loggedIn,
        updatedAt: updatedAt,
        items: items,
      };
      FollowUpdatesPublisher.publishSnapshot(ctx, snapshot)
        .then((): void => result.success(true))
        .catch((): void => result.success(false));
      return;
    }

    if (call.method === 'clearFollowUpdates') {
      const ctx: common.UIAbilityContext | null = this.abilityContext;
      if (ctx === null) {
        result.success(false);
        return;
      }
      const rawLoggedIn: Object | undefined = call.argument('loggedIn');
      const loggedIn: boolean = rawLoggedIn === true;
      FollowUpdatesPublisher.clearSnapshot(ctx, loggedIn)
        .then((): void => result.success(true))
        .catch((): void => result.success(false));
      return;
    }

    if (call.method === 'consumePendingRoute') {
      const route: FollowCardRoute | null = this.pendingRoute
        ?? AppStorage.get<FollowCardRoute>(PENDING_FOLLOW_ROUTE)
        ?? null;
      this.pendingRoute = null;
      AppStorage.delete(PENDING_FOLLOW_ROUTE);
      if (route === null) {
        result.success(null);
        return;
      }
      const payload: Record<string, Object> = {
        'action': route.action,
        'bvid': route.bvid,
        'aid': route.aid,
      };
      result.success(payload);
      return;
    }

    result.notImplemented();
  }

  private parseItems(rawItems: Object | undefined): Array<FollowUpdateVideo> {
    const out: Array<FollowUpdateVideo> = [];
    if (!Array.isArray(rawItems)) return out;
    for (const raw of rawItems as Array<Object>) {
      if (raw === null || raw === undefined || typeof raw !== 'object') continue;
      const bvid: string = this.readString(raw, 'bvid');
      const aid: number = this.readInt(raw, 'aid');
      const title: string = this.readString(raw, 'title');
      if (title.length === 0 || (bvid.length === 0 && aid <= 0)) continue;
      out.push({
        bvid: bvid,
        aid: aid,
        title: title,
        author: this.readString(raw, 'author'),
        publishedLabel: this.readString(raw, 'publishedLabel'),
        cover: this.readString(raw, 'cover'),
        imageKey: '',
      });
      if (out.length >= MAX_WIDGET_ITEMS) break;
    }
    return out;
  }

  private readField(entry: Object, key: string): Object | undefined {
    if (entry instanceof Map) {
      return (entry as Map<Object, Object>).get(key);
    }
    return (entry as Record<string, Object>)[key];
  }

  private readString(entry: Object, key: string): string {
    const val: Object | undefined = this.readField(entry, key);
    return typeof val === 'string' ? val : '';
  }

  private readInt(entry: Object, key: string): number {
    const val: Object | undefined = this.readField(entry, key);
    if (typeof val === 'number' && Number.isFinite(val)) return Math.floor(val);
    if (typeof val === 'string') {
      const parsed: number = Number(val);
      return Number.isSafeInteger(parsed) && parsed > 0 ? parsed : 0;
    }
    return 0;
  }
}
