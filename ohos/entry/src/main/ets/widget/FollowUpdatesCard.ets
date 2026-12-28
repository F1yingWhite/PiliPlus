import {
  FOLLOW_FEED_ACTION,
  FOLLOW_LOGIN_ACTION,
  FOLLOW_REFRESH_ACTION,
  FOLLOW_VIDEO_ACTION,
  FollowUpdateVideo,
} from './FollowUpdatesData';

const storage: LocalStorage = new LocalStorage();

@Entry(storage)
@Component
struct FollowUpdatesCard {
  @LocalStorageProp('followState') followState: string = 'loading';
  @LocalStorageProp('followVideos') followVideos: Array<FollowUpdateVideo> = [];

  private open(action: string, bvid: string = '', aid: number = 0): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { cardAction: action, bvid: bvid, aid: String(aid) }
    });
  }

  private refresh(): void {
    postCardAction(this, { action: 'message', params: { action: FOLLOW_REFRESH_ACTION } });
  }

  @Builder
  private Header() {
    Row({ space: 6 }) {
      Row({ space: 7 }) {
        Row() {
          Image($r('app.media.ic_tab_dynamic'))
            .width(13)
            .height(13)
            .fillColor($r('app.color.card_follow_accent'))
        }
        .width(22)
        .height(22)
        .borderRadius(7)
        .backgroundColor($r('app.color.card_follow_control'))
        .justifyContent(FlexAlign.Center)

        Text('关注更新')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.card_follow_text'))
          .maxLines(1)
      }
      Blank()
      if (this.followState === 'ready' || this.followState === 'empty') {
        Row() {
          Image($r('app.media.ic_refresh'))
            .width(12)
            .height(12)
            .fillColor($r('app.color.card_follow_secondary'))
        }
        .width(24)
        .height(24)
        .borderRadius(12)
        .backgroundColor($r('app.color.card_follow_control'))
        .justifyContent(FlexAlign.Center)
        .accessibilityText('刷新投稿')
        .onClick(() => this.refresh())
      }
      if (this.followState !== 'login' && this.followState !== 'loading') {
        Row({ space: 2 }) {
          Text('更多')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.card_follow_secondary'))
          Image($r('app.media.ic_arrow_right'))
            .width(10)
            .height(10)
            .fillColor($r('app.color.card_follow_secondary'))
        }
        .height(24)
        .padding({ left: 9, right: 7 })
        .backgroundColor($r('app.color.card_follow_control'))
        .borderRadius(12)
        .accessibilityText('更多关注视频')
        .onClick(() => this.open(FOLLOW_FEED_ACTION))
      }
    }
    .width('100%')
    .height(24)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private Video(video: FollowUpdateVideo) {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.BottomStart }) {
        if (video.imageKey.length > 0) {
          Image('memory://' + video.imageKey)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
        } else {
          Row() {
            Image($r('app.media.bilix_logo_tv'))
              .width(24)
              .height(24)
              .fillColor($r('app.color.card_follow_secondary'))
              .opacity(0.6)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        }
        if (video.author.length > 0 || (video.publishedLabel ?? '').length > 0) {
          Row({ space: 5 }) {
            Text(video.author)
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor(Color.White)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if ((video.publishedLabel ?? '').length > 0) {
              Text(video.publishedLabel)
                .fontSize(10)
                .fontColor('#E6FFFFFF')
                .maxLines(1)
            }
          }
          .width('100%')
          .height(28)
          .padding({ left: 8, right: 8, top: 8, bottom: 4 })
          .alignItems(VerticalAlign.Bottom)
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [['#00101218', 0], ['#59101218', 0.45], ['#D9101218', 1]],
          })
        }
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor($r('app.color.card_follow_cover'))
      .borderRadius(12)
      .border({ width: 0.5, color: '#148892A0' })
      .clip(true)

      Text(video.title)
        .fontSize(12)
        .lineHeight(16)
        .width('100%')
        .height(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.card_follow_text'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 1, right: 1 })
    }
    .height('100%')
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .accessibilityText(video.title + '，' + video.author)
    .onClick(() => this.open(FOLLOW_VIDEO_ACTION, video.bvid, video.aid))
  }

  @Builder
  private Status() {
    Column({ space: 8 }) {
      if (this.followState === 'login') {
        Text('登录后查看关注的 UP 主投稿')
          .fontSize(13)
          .fontColor($r('app.color.card_follow_secondary'))
        Text('去登录')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.card_follow_accent'))
          .padding({ left: 16, right: 16, top: 6, bottom: 6 })
          .borderRadius(999)
          .backgroundColor($r('app.color.card_follow_control'))
          .onClick(() => this.open(FOLLOW_LOGIN_ACTION))
      } else if (this.followState === 'error') {
        Text('暂时无法加载投稿')
          .fontSize(13)
          .fontColor($r('app.color.card_follow_secondary'))
        Text('重试')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.card_follow_accent'))
          .padding({ left: 16, right: 16, top: 6, bottom: 6 })
          .borderRadius(999)
          .backgroundColor($r('app.color.card_follow_control'))
          .onClick(() => this.refresh())
      } else {
        Text(this.followState === 'empty' ? '最近没有新投稿' : '正在加载投稿…')
          .fontSize(13)
          .fontColor($r('app.color.card_follow_secondary'))
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column({ space: 8 }) {
      this.Header()
      if (this.followState === 'ready' && this.followVideos.length > 0) {
        Row({ space: 10 }) {
          ForEach(this.followVideos, (video: FollowUpdateVideo) => {
            this.Video(video)
          }, (video: FollowUpdateVideo): string => video.bvid + ':' + String(video.aid) + ':' + video.imageKey)
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        this.Status()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 14, right: 14, top: 11, bottom: 12 })
    .backgroundColor($r('app.color.card_follow_background'))
    .borderRadius(20)
    .border({ width: 0.5, color: '#148892A0' })
    .clip(true)
  }
}
