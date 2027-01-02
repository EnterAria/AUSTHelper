// 第二课堂(win.9xueqi.com)数据模型

@ObservedV2
export class ScSession {
  @Trace
  token: string = ''
  @Trace
  userId: string = ''
  @Trace
  userName: string = ''
  @Trace
  account: string = ''
  @Trace
  autoLogin: boolean = false

  hasToken(): boolean {
    return this.token.trim().length > 0
  }
}

export function getEmptyScSession(): ScSession {
  return new ScSession()
}

export class ScUserInfo {
  id: string = ''
  name: string = ''
  code: string = ''
  schoolName: string = ''
  collegeName: string = ''
  majorName: string = ''
  className: string = ''
  grade: string = ''
  avatar: string = ''
  hours: number = 0
  score: number = 0
  credit: number = 0
}

export class ScAchievementTag {
  name: string = ''
  hours: number = 0
  showText: string = ''
  minHours: number = 0
}

export class ScAchievementDetail {
  user: ScUserInfo = new ScUserInfo()
  tags: ScAchievementTag[] = []
}

export class ScTranscriptItem {
  classifyName: string = ''
  typeName: string = ''
  rtHours: number = 0
  rtScore: number = 0
  minHours: number = 0
  minScore: number = 0
  isQualified: boolean = false
}

export class ScActivityItem {
  id: string = ''
  name: string = ''
  logo: string = ''
  classifyName: string = ''
  hours: number = 0
  startTime: number = 0
  endTime: number = 0
  enrollStartTime: number = 0
  enrollEndTime: number = 0
  address: string = ''
  organizationName: string = ''
  enrollCount: number = 0
  peopleLimit: number = 0
  status: number = 0
  applyStatus: number = 0
  cancelStatus: number = 0
  isPostHomework: boolean = false
  isFull: boolean = false
  isAbleEnroll: boolean = false
}

export class ScManagerInfo {
  id: string = ''
  name: string = ''
}

export class ScActivityDetail {
  id: string = ''
  name: string = ''
  logo: string = ''
  classifyName: string = ''
  hours: number = 0
  startTime: number = 0
  endTime: number = 0
  enrollStartTime: number = 0
  enrollEndTime: number = 0
  address: string = ''
  organizationName: string = ''
  introduce: string = ''
  contact: string = ''
  manager: ScManagerInfo = new ScManagerInfo()
  status: number = 0
  applyStatus: number = 0
  attendanceType: number = 0
  signWay: string = ''
  cancelStatus: number = 0
  signType: number = 0
  signSwitch: number = 0
  isSubmitWork: number = 2
  isPostHomework: boolean = false
  rejection: string = ''
  materialsRequired: boolean = false
  files: ScAttachment[] = []
  enrollCount: number = 0
  peopleLimit: number = 0
}

export class ScAttachment {
  id: number = 0
  name: string = ''
  url: string = ''
  size: number = 0
  type: number = 0
}

export class ScWork {
  introduce: string = ''
  attachment: ScAttachment[] = []
}

export class ScNotice {
  content: string = ''
  ctime: number = 0
}

export class ScNoticePage {
  list: ScNotice[] = []
  more: boolean = false
}

export class ScAttendance {
  type: number = 0
  signTime: number = 0
  isSupplement: boolean = false
}

export interface ScActivityRequest {
  activityId: string
}

export interface ScHomeworkRequest extends ScActivityRequest {
  introduce: string
  attachment: ScAttachment[]
}

export interface ScPageRequest {
  pageNum: number
  pageSize: number
}

export interface ScNoticeRequest extends ScPageRequest {
  activityId: string
}

export interface ScHistoryRequest extends ScActivityRequest {
  userId: string
}

export class ScListResult {
  total: number = 0
  pageNum: number = 1
  pageSize: number = 10
  list: ScActivityItem[] = []
}

// 扫描签到二维码解析结果
export class ScScanInfo {
  activityId: string = ''
  userId: string = ''
  sp: string = ''
  isSignIn: string = ''
  type: string = ''
}

export class ScActionResult {
  ok: boolean = false
  msg: string = ''

  constructor(ok: boolean, msg: string) {
    this.ok = ok
    this.msg = msg
  }
}

// ---- 请求参数 ----
export interface ScLoginRequest {
  schoolCode: string;
  code: string;
  password: string;
}

export interface ScIdRequest {
  id: string;
}

export interface ScCancelEnrollRequest {
  id: string;
  applyInfo: string;
}

export interface ScSignInOutRequest {
  id: string;
  userId: string;
  type: string;
  sp: string;
}

export interface ScTranscriptRequest {
  pageNum: number;
  pageSize: number;
  scoreStatus: number;
}

export interface ScActivityListRequest {
  search: string;
  pageNum: number;
  pageSize: number;
  sortType: number;
  classifyId: number;
  status: string;
  level: number;
  organizationName: string;
  fieldType: string;
  keyWord: string;
}

export interface ScMyActivityListRequest {
  pageNum: number;
  pageSize: number;
  applyStatus: string;
  status: string;
  queryType: string;
}
