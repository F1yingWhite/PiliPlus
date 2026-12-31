import common from '@ohos.app.ability.common';
import { AVVolumePanel } from '@kit.AudioKit';
import { FlutterPage } from '@ohos/flutter_ohos';
import {
  AV_VOLUME_PANEL_LEVEL_KEY,
  AV_VOLUME_PANEL_READY_KEY,
} from '../bili_plugins/BiliDevicePlugin';

let storage = LocalStorage.getShared();
const EVENT_BACK_PRESS = 'EVENT_BACK_PRESS';

/**
 * Isolated child component so volume level updates never invalidate the root
 * Index / FlutterPage tree, and AVVolumePanel is mounted lazily only after
 * the first in-player volume gesture writes AV_VOLUME_PANEL_READY_KEY.
 */
@Component
struct HiddenVolumePanel {
  @StorageProp(AV_VOLUME_PANEL_LEVEL_KEY) volumePanelLevel: number = 0;
  @StorageProp(AV_VOLUME_PANEL_READY_KEY) volumePanelReady: boolean = false;

  build() {
    if (this.volumePanelReady) {
      AVVolumePanel({
        volumeLevel: this.volumePanelLevel,
        volumeParameter: {
          position: {
            x: -1,
            y: -1,
          },
        },
      })
        .width(0)
        .height(0)
        .hitTestBehavior(HitTestMode.None)
        .focusable(false)
        .accessibilityLevel('no')
    }
  }
}

@Entry(storage)
@Component
struct Index {
  private context = getContext(this) as common.UIAbilityContext;
  @LocalStorageLink('viewId') viewId: string = '';

  build() {
    Stack() {
      HiddenVolumePanel()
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
