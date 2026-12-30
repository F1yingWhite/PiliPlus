import common from '@ohos.app.ability.common';
import { AVVolumePanel } from '@kit.AudioKit';
import { FlutterPage } from '@ohos/flutter_ohos';
import {
  AV_VOLUME_PANEL_LEVEL_KEY,
  AV_VOLUME_PANEL_READY_KEY,
  SystemVolumeInfo,
  readSystemVolumeInfo,
  readSystemVolumeSync,
} from '../bili_plugins/BiliDevicePlugin';

let storage = LocalStorage.getShared();
const EVENT_BACK_PRESS = 'EVENT_BACK_PRESS';

@Entry(storage)
@Component
struct Index {
  private context = getContext(this) as common.UIAbilityContext;
  @LocalStorageLink('viewId') viewId: string = '';
  @StorageProp(AV_VOLUME_PANEL_LEVEL_KEY) volumePanelLevel: number = 0;
  @StorageProp(AV_VOLUME_PANEL_READY_KEY) volumePanelReady: boolean = false;

  aboutToAppear(): void {
    if (AppStorage.get<boolean>(AV_VOLUME_PANEL_READY_KEY) === true) {
      return;
    }
    const syncInfo: SystemVolumeInfo | null = readSystemVolumeSync();
    if (syncInfo !== null) {
      AppStorage.setOrCreate(AV_VOLUME_PANEL_LEVEL_KEY, syncInfo.current);
      AppStorage.setOrCreate(AV_VOLUME_PANEL_READY_KEY, true);
      return;
    }
    readSystemVolumeInfo().then((info: SystemVolumeInfo): void => {
      if (AppStorage.get<boolean>(AV_VOLUME_PANEL_READY_KEY) !== true) {
        AppStorage.setOrCreate(AV_VOLUME_PANEL_LEVEL_KEY, info.current);
        AppStorage.setOrCreate(AV_VOLUME_PANEL_READY_KEY, true);
      }
    }).catch((): void => {});
  }

  build() {
    Stack() {
      if (this.volumePanelReady) {
        // Hidden system AVVolumePanel (position off-screen) lets PiliPlus drive
        // real HarmonyOS system media volume while keeping its custom volume HUD.
        AVVolumePanel({
          volumeLevel: this.volumePanelLevel,
          volumeParameter: {
            position: {
              x: -1,
              y: -1,
            },
          },
        })
      }
      FlutterPage({
        viewId: this.viewId,
        xComponentRenderFit: RenderFit.TOP_LEFT,
        enableFrameCacheForSmooth: true,
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.start_window_background'))
  }

  onBackPress(): boolean {
    this.context.eventHub.emit(EVENT_BACK_PRESS);
    return true;
  }
}
