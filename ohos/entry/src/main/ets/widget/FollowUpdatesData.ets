export const FOLLOW_FORM_NAME: string = 'FollowUpdates';
export const FOLLOW_VIDEO_ACTION: string = 'followVideo';
export const FOLLOW_FEED_ACTION: string = 'followFeed';
export const FOLLOW_LOGIN_ACTION: string = 'followLogin';
export const FOLLOW_REFRESH_ACTION: string = 'followRefresh';
export const PENDING_FOLLOW_ROUTE: string = 'pendingFollowCardRoute';
export const FOLLOW_VIDEO_TAB_REQUEST: string = 'followCardVideoTabRequest';

export interface FollowUpdateVideo {
  bvid: string;
  aid: number;
  title: string;
  author: string;
  publishedLabel?: string;
  cover: string;
  imageKey: string;
}

export interface FollowCardRoute {
  action: string;
  bvid: string;
  aid: number;
}

export interface FollowUpdatesSnapshot {
  loggedIn: boolean;
  updatedAt: number;
  items: Array<FollowUpdateVideo>;
}
