import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  FOLLOW_FORM_NAME,
  FollowUpdatesSnapshot,
  FollowUpdateVideo,
} from './FollowUpdatesData';

interface FollowFormData {
  followState: string;
  followVideos: Array<FollowUpdateVideo>;
  formImages?: Record<string, number>;
}

const TAG: string = 'FollowUpdatesForm';
const SNAPSHOT_FILE: string = 'follow_updates_snapshot.json';
const COVER_LIMIT: number = 256 * 1024;
const MAX_CARD_ITEMS: number = 2;

export class FollowUpdatesPublisher {
  private static imageSequence: number = 0;

  static temporaryData(
    state: string,
    videos: Array<FollowUpdateVideo> = [],
  ): formBindingData.FormBindingData {
    const sanitized: Array<FollowUpdateVideo> = videos.slice(0, MAX_CARD_ITEMS).map(
      (video: FollowUpdateVideo): FollowUpdateVideo => ({
        bvid: video.bvid,
        aid: video.aid,
        title: video.title,
        author: video.author,
        publishedLabel: video.publishedLabel ?? '',
        cover: '',
        imageKey: '',
      }),
    );
    const data: FollowFormData = { followState: state, followVideos: sanitized };
    return formBindingData.createFormBindingData(data);
  }

  static readSnapshot(context: common.Context): FollowUpdatesSnapshot {
    const empty: FollowUpdatesSnapshot = { loggedIn: false, updatedAt: 0, items: [] };
    try {
      const path: string = FollowUpdatesPublisher.snapshotPath(context);
      if (!fs.accessSync(path)) return empty;
      const stat: fs.Stat = fs.statSync(path);
      if (!stat.isFile() || stat.size <= 0 || stat.size > 128 * 1024) return empty;
      const file: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
      try {
        const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
        const readBytes: number = fs.readSync(file.fd, buffer);
        if (readBytes <= 0) return empty;
        const text: string = util.TextDecoder.create('utf-8')
          .decodeToString(new Uint8Array(buffer, 0, readBytes));
        const raw: Record<string, Object> = JSON.parse(text) as Record<string, Object>;
        const loggedIn: boolean = raw['loggedIn'] === true;
        const updatedAt: number = typeof raw['updatedAt'] === 'number' ? raw['updatedAt'] as number : 0;
        const rawItems: Object | undefined = raw['items'];
        const items: Array<FollowUpdateVideo> = [];
        if (Array.isArray(rawItems)) {
          for (const entry of rawItems as Array<Object>) {
            const parsed: FollowUpdateVideo | null = FollowUpdatesPublisher.parseVideo(entry);
            if (parsed !== null) {
              items.push(parsed);
              if (items.length >= MAX_CARD_ITEMS) break;
            }
          }
        }
        return { loggedIn: loggedIn, updatedAt: updatedAt, items: items };
      } finally {
        try { fs.closeSync(file); } catch (_) {}
      }
    } catch (error) {
      hilog.warn(0, TAG, 'Read snapshot failed: %{public}s', String(error));
      return empty;
    }
  }

  static saveSnapshot(context: common.Context, snapshot: FollowUpdatesSnapshot): void {
    try {
      const normalized: FollowUpdatesSnapshot = {
        loggedIn: snapshot.loggedIn,
        updatedAt: snapshot.updatedAt > 0 ? snapshot.updatedAt : Date.now(),
        items: snapshot.items.slice(0, MAX_CARD_ITEMS).map((item: FollowUpdateVideo): FollowUpdateVideo => ({
          bvid: item.bvid,
          aid: item.aid,
          title: item.title,
          author: item.author,
          publishedLabel: item.publishedLabel ?? '',
          cover: FollowUpdatesPublisher.toHttps(item.cover),
          imageKey: '',
        })),
      };
      const path: string = FollowUpdatesPublisher.snapshotPath(context);
      const tmpPath: string = path + '.tmp';
      const bytes: Uint8Array = new util.TextEncoder().encodeInto(JSON.stringify(normalized));
      const data: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      const file: fs.File = fs.openSync(
        tmpPath,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC,
      );
      try {
        fs.writeSync(file.fd, data);
      } finally {
        try { fs.closeSync(file); } catch (_) {}
      }
      fs.renameSync(tmpPath, path);
    } catch (error) {
      hilog.warn(0, TAG, 'Save snapshot failed: %{public}s', String(error));
    }
  }

  static async publishSnapshot(
    context: common.Context,
    snapshot: FollowUpdatesSnapshot,
    targetIds?: Array<string>,
  ): Promise<void> {
    FollowUpdatesPublisher.saveSnapshot(context, snapshot);
    const ids: Array<string> = targetIds !== undefined && targetIds.length > 0
      ? targetIds
      : await FollowUpdatesPublisher.activeFormIds();
    if (ids.length === 0) return;
    await FollowUpdatesPublisher.renderSnapshotToForms(context, ids, snapshot);
  }

  static async clearSnapshot(context: common.Context, loggedIn: boolean = false): Promise<void> {
    const empty: FollowUpdatesSnapshot = {
      loggedIn: loggedIn,
      updatedAt: Date.now(),
      items: [],
    };
    await FollowUpdatesPublisher.publishSnapshot(context, empty);
  }

  static async refreshFromSnapshot(context: common.Context, ids: Array<string>): Promise<void> {
    if (ids.length === 0) return;
    const snapshot: FollowUpdatesSnapshot = FollowUpdatesPublisher.readSnapshot(context);
    await FollowUpdatesPublisher.renderSnapshotToForms(context, ids, snapshot);
  }

  static async refreshPublished(context: common.Context): Promise<void> {
    const ids: Array<string> = await FollowUpdatesPublisher.activeFormIds();
    if (ids.length === 0) return;
    await FollowUpdatesPublisher.refreshFromSnapshot(context, ids);
  }

  private static async activeFormIds(): Promise<Array<string>> {
    try {
      const forms: Array<formInfo.RunningFormInfo> = await formProvider.getPublishedRunningFormInfos();
      return forms
        .filter((info: formInfo.RunningFormInfo): boolean => info.formName === FOLLOW_FORM_NAME)
        .map((info: formInfo.RunningFormInfo): string => info.formId);
    } catch (error) {
      hilog.warn(0, TAG, 'Query forms failed: %{public}s', String(error));
      return [];
    }
  }

  private static async renderSnapshotToForms(
    context: common.Context,
    ids: Array<string>,
    snapshot: FollowUpdatesSnapshot,
  ): Promise<void> {
    if (!snapshot.loggedIn) {
      await FollowUpdatesPublisher.updateForms(ids, FollowUpdatesPublisher.temporaryData('login'));
      return;
    }
    const items: Array<FollowUpdateVideo> = snapshot.items.slice(0, MAX_CARD_ITEMS);
    if (items.length === 0) {
      await FollowUpdatesPublisher.updateForms(ids, FollowUpdatesPublisher.temporaryData('empty'));
      return;
    }

    const covers: Array<ArrayBuffer | null> = await Promise.all(
      items.map((video: FollowUpdateVideo): Promise<ArrayBuffer | null> =>
        FollowUpdatesPublisher.downloadCover(video.cover)),
    );

    const files: Array<fs.File> = [];
    const paths: Array<string> = [];
    const images: Record<string, number> = {};
    const videos: Array<FollowUpdateVideo> = [];
    const tempDir: string = context.tempDir;

    try {
      for (let i: number = 0; i < items.length; i++) {
        const video: FollowUpdateVideo = items[i];
        const bytes: ArrayBuffer | null = covers[i];
        let imageKey: string = '';
        if (bytes !== null && bytes.byteLength > 0) {
          const key: string = 'follow_' + String(Date.now()) + '_' + String(++FollowUpdatesPublisher.imageSequence);
          const path: string = tempDir + '/' + key + '.jpg';
          try {
            const file: fs.File = fs.openSync(
              path,
              fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC,
            );
            files.push(file);
            paths.push(path);
            if (fs.writeSync(file.fd, bytes) === bytes.byteLength) {
              images[key] = file.fd;
              imageKey = key;
            }
          } catch (_) {}
        }
        videos.push({
          bvid: video.bvid,
          aid: video.aid,
          title: video.title,
          author: video.author,
          publishedLabel: video.publishedLabel ?? '',
          cover: '',
          imageKey: imageKey,
        });
      }
      const data: FollowFormData = { followState: 'ready', followVideos: videos };
      if (Object.keys(images).length > 0) {
        data.formImages = images;
      }
      await FollowUpdatesPublisher.updateForms(ids, formBindingData.createFormBindingData(data));
    } finally {
      files.forEach((file: fs.File): void => { try { fs.closeSync(file); } catch (_) {} });
      paths.forEach((path: string): void => { try { fs.unlinkSync(path); } catch (_) {} });
    }
  }

  private static async downloadCover(rawUrl: string): Promise<ArrayBuffer | null> {
    const url: string = FollowUpdatesPublisher.toHttps(rawUrl);
    if (!/^https:\/\/i[0-9]+\.hdslb\.com\/bfs\//.test(url)) return null;
    const resizedUrl: string = url.split('@')[0] + '@480w_270h_1c.jpg';
    const client: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await client.request(resizedUrl, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 2500,
        readTimeout: 2500,
        header: {
          'Referer': 'https://www.bilibili.com',
          'User-Agent': 'Mozilla/5.0 (HarmonyOS; BiliHarmony)',
        },
      });
      if (response.responseCode !== 200) return null;
      if (!(response.result instanceof ArrayBuffer)) return null;
      const buf: ArrayBuffer = response.result as ArrayBuffer;
      if (buf.byteLength <= 0 || buf.byteLength > COVER_LIMIT) return null;
      return buf;
    } catch (_) {
      return null;
    } finally {
      try { client.destroy(); } catch (_) {}
    }
  }

  private static async updateForms(
    ids: Array<string>,
    data: formBindingData.FormBindingData,
  ): Promise<void> {
    const results = await Promise.allSettled(
      ids.map((id: string): Promise<void> => formProvider.updateForm(id, data)),
    );
    for (const res of results) {
      if (res.status === 'rejected') {
        hilog.warn(0, TAG, 'Widget update rejected');
      }
    }
  }

  private static snapshotPath(context: common.Context): string {
    try {
      const appDir: string = context.getApplicationContext().filesDir;
      if (appDir.length > 0) return appDir + '/' + SNAPSHOT_FILE;
    } catch (_) {}
    return context.filesDir + '/' + SNAPSHOT_FILE;
  }

  private static parseVideo(entry: Object): FollowUpdateVideo | null {
    if (entry === null || typeof entry !== 'object') return null;
    const rec: Record<string, Object> = entry as Record<string, Object>;
    const bvid: string = typeof rec['bvid'] === 'string' ? rec['bvid'] as string : '';
    const aidRaw: Object | undefined = rec['aid'];
    const aid: number = typeof aidRaw === 'number' && Number.isFinite(aidRaw) ? Math.floor(aidRaw) : 0;
    const title: string = typeof rec['title'] === 'string' ? rec['title'] as string : '';
    if (title.length === 0 || (bvid.length === 0 && aid <= 0)) return null;
    const author: string = typeof rec['author'] === 'string' ? rec['author'] as string : '';
    const publishedLabel: string = typeof rec['publishedLabel'] === 'string' ? rec['publishedLabel'] as string : '';
    const cover: string = typeof rec['cover'] === 'string' ? rec['cover'] as string : '';
    return {
      bvid: bvid,
      aid: aid,
      title: title,
      author: author,
      publishedLabel: publishedLabel,
      cover: FollowUpdatesPublisher.toHttps(cover),
      imageKey: '',
    };
  }

  private static toHttps(url: string): string {
    const trimmed: string = url.trim();
    if (trimmed.startsWith('//')) return 'https:' + trimmed;
    if (trimmed.startsWith('http://')) return 'https://' + trimmed.substring(7);
    return trimmed;
  }
}
