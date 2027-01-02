import { ScUpload, uploadScFiles } from './SecondClassUpload'
import { http } from '@kit.NetworkKit'
import { httpUtil } from "./HttpUtil";
import { clearSecret, loadMigratedSecret, saveSecret } from './MobileLoginStore'
import { preferencesUtil } from "preference";
import { austLogger } from "austlogger";
import {
  ScAchievementDetail,
  ScAchievementTag,
  ScActivityDetail,
  ScActivityItem,
  ScAttachment,
  ScActivityRequest,
  ScHomeworkRequest,
  ScHistoryRequest,
  ScPageRequest,
  ScNoticeRequest,
  ScNotice,
  ScNoticePage,
  ScAttendance,
  ScWork,
  ScActionResult,
  ScActivityListRequest,
  ScCancelEnrollRequest,
  ScIdRequest,
  ScListResult,
  ScLoginRequest,
  ScManagerInfo,
  ScMyActivityListRequest,
  ScScanInfo,
  ScSession,
  ScSignInOutRequest,
  ScTranscriptItem,
  ScTranscriptRequest,
  ScUserInfo,
  getEmptyScSession
} from "./SecondClassTypes";

export const SC_BASE_URL: string = 'https://win.9xueqi.com/api/app/client/v1/'
// 安徽理工大学在第二课堂平台的固定学校编号
export const SC_SCHOOL_ID: string = '10361'
export const SC_SCHOOL_NAME: string = '安徽理工大学'
const SC_TAG: string = 'SecondClass'

// 第二课堂活动状态集合
export const SC_STATUS_CAN_ENROLL: string = '4,5,6,7'
export const SC_STATUS_FINISHED: string = '8,9,10,11,12'
export const SC_STATUS_MY_ALL: string = '1,2,3,4,5,6,7,8,9,10,11,12'
export const SC_STATUS_MY_WAIT_ENROLL: string = '4'
export const SC_STATUS_MY_ENROLLING: string = '5'
export const SC_STATUS_MY_WAIT_START: string = '6'
export const SC_STATUS_MY_RUNNING: string = '7'

type ScJsonValue = object | string | number | boolean | null | undefined

function scProp(obj: ScJsonValue, key: string): ScJsonValue {
  if (obj === null || typeof obj !== 'object' || Array.isArray(obj)) {
    return undefined
  }
  try {
    return Reflect.get(obj as object, key) as ScJsonValue
  } catch (_) {
    return undefined
  }
}

function scStr(value: ScJsonValue): string {
  if (typeof value === 'string') {
    return value.trim()
  }
  if (typeof value === 'number' && Number.isFinite(value)) {
    return value.toString()
  }
  return ''
}

function scFirstStr(obj: ScJsonValue, keys: string[]): string {
  if (obj === null || typeof obj !== 'object' || Array.isArray(obj)) {
    return ''
  }
  const raw = obj as object
  for (let i = 0; i < keys.length; i++) {
    const text = scStr(scProp(raw, keys[i]))
    if (text.length > 0) {
      return text
    }
  }
  return ''
}

function scNum(value: ScJsonValue): number {
  if (typeof value === 'number') {
    return Number.isFinite(value) ? value : 0
  }
  if (typeof value === 'string') {
    const parsed = parseFloat(value)
    return Number.isFinite(parsed) ? parsed : 0
  }
  return 0
}

function scBool(value: ScJsonValue): boolean {
  if (typeof value === 'boolean') {
    return value
  }
  if (typeof value === 'number') {
    return value === 1
  }
  if (typeof value === 'string') {
    return value === '1' || value === 'true'
  }
  return false
}

function scObj(value: ScJsonValue): object | undefined {
  if (value !== null && value !== undefined && typeof value === 'object' && !Array.isArray(value)) {
    return value as object
  }
  return undefined
}

function scArray(value: ScJsonValue): object[] {
  if (Array.isArray(value)) {
    const result: object[] = []
    const arr = value as ScJsonValue[]
    for (let i = 0; i < arr.length; i++) {
      const item = scObj(arr[i])
      if (item !== undefined) {
        result.push(item)
      }
    }
    return result
  }
  return []
}

function parseScUserInfo(raw: object): ScUserInfo {
  const info = new ScUserInfo()
  info.id = scFirstStr(raw, ['id'])
  info.name = scFirstStr(raw, ['name'])
  info.code = scFirstStr(raw, ['code'])
  info.schoolName = scFirstStr(raw, ['schoolName'])
  info.collegeName = scFirstStr(raw, ['collegeName'])
  info.majorName = scFirstStr(raw, ['majorName'])
  info.className = scFirstStr(raw, ['className'])
  info.grade = scFirstStr(raw, ['grade'])
  info.avatar = scFirstStr(raw, ['avatar'])
  info.hours = scNum(scProp(raw, 'hours'))
  info.score = scNum(scProp(raw, 'score'))
  info.credit = scNum(scProp(raw, 'credit'))
  return info
}

function parseScActivityItem(raw: object): ScActivityItem {
  const item = new ScActivityItem()
  item.id = scFirstStr(raw, ['id'])
  item.name = scFirstStr(raw, ['name'])
  item.logo = scFirstStr(raw, ['logo'])
  item.classifyName = scFirstStr(raw, ['classifyName'])
  item.hours = scNum(scProp(raw, 'hours'))
  item.startTime = scNum(scProp(raw, 'startTime'))
  item.endTime = scNum(scProp(raw, 'endTime'))
  item.enrollStartTime = scNum(scProp(raw, 'enrollStartTime'))
  item.enrollEndTime = scNum(scProp(raw, 'enrollEndTime'))
  item.address = scFirstStr(raw, ['address'])
  item.organizationName = scFirstStr(raw, ['organizationName'])
  item.enrollCount = scNum(scFirstStr(raw, ['joinMemberCount', 'enrollCount']))
  item.peopleLimit = scNum(scProp(raw, 'peopleLimit'))
  // 活动广场列表用 activityStatus，我的活动列表用 status
  const listStatus = scNum(scProp(raw, 'status'))
  item.status = listStatus > 0 ? listStatus : scNum(scProp(raw, 'activityStatus'))
  item.applyStatus = scNum(scProp(raw, 'applyStatus'))
  item.cancelStatus = scNum(scProp(raw, 'cancelStatus'))
  item.isPostHomework = scBool(scProp(raw, 'isPostHomework'))
  item.isFull = scBool(scProp(raw, 'isfull'))
  item.isAbleEnroll = scBool(scProp(raw, 'isAbleEnroll'))
  return item
}

function parseAttachments(data: object): ScAttachment[] {
  return scArray(scProp(data, 'attachment')).map((raw: object) => {
    const file = new ScAttachment()
    file.id = scNum(scProp(raw, 'id'))
    file.name = scFirstStr(raw, ['name'])
    file.url = scFirstStr(raw, ['url'])
    file.size = scNum(scProp(raw, 'size'))
    file.type = scNum(scProp(raw, 'type'))
    return file
  })
}

function parseScActivityDetail(raw: object): ScActivityDetail {
  const detail = new ScActivityDetail()
  detail.id = scFirstStr(raw, ['id'])
  detail.name = scFirstStr(raw, ['name'])
  detail.logo = scFirstStr(raw, ['logo'])
  detail.classifyName = scFirstStr(raw, ['classifyName'])
  detail.hours = scNum(scProp(raw, 'hours'))
  detail.startTime = scNum(scProp(raw, 'startTime'))
  detail.endTime = scNum(scProp(raw, 'endTime'))
  detail.enrollStartTime = scNum(scProp(raw, 'enrollStartTime'))
  detail.enrollEndTime = scNum(scProp(raw, 'enrollEndTime'))
  detail.address = scFirstStr(raw, ['address'])
  detail.organizationName = scFirstStr(raw, ['organizationName'])
  detail.introduce = scFirstStr(raw, ['introduce'])
  detail.contact = scFirstStr(raw, ['contact'])
  detail.status = scNum(scFirstStr(raw, ['status', 'activityStatus']))
  detail.applyStatus = scNum(scProp(raw, 'applyStatus'))
  detail.attendanceType = scNum(scProp(raw, 'attendanceType'))
  detail.signWay = scFirstStr(raw, ['signWay'])
  detail.cancelStatus = scNum(scProp(raw, 'cancelStatus'))
  detail.signType = scNum(scProp(raw, 'signType'))
  detail.signSwitch = scNum(scProp(raw, 'signSwitch'))
  detail.isSubmitWork = scNum(scFirstStr(raw, ['isSubmitWork']) || '2')
  detail.isPostHomework = scBool(scProp(raw, 'isPostHomework'))
  detail.rejection = scFirstStr(raw, ['applyRejectReason', 'auditRejectReason'])
  // 未报名的广场访客也可能收到 3，此时没有申请编号和驳回原因。
  if (detail.applyStatus === 3 && !detail.rejection && !scFirstStr(raw, ['applyId'])) {
    detail.applyStatus = 0
  }
  detail.materialsRequired = scBool(scProp(raw, 'enrollMaterial'))
  detail.files = parseAttachments(raw)
  detail.enrollCount = scNum(scFirstStr(raw, ['joinMemberCount', 'enrollCount']))
  detail.peopleLimit = scNum(scProp(raw, 'peopleLimit'))
  const managerRaw = scObj(scProp(raw, 'manager'))
  if (managerRaw !== undefined) {
    const manager = new ScManagerInfo()
    manager.id = scFirstStr(managerRaw, ['id'])
    manager.name = scFirstStr(managerRaw, ['name'])
    detail.manager = manager
  }
  return detail
}

@ObservedV2
export class SecondClassClient {
  @Trace
  session: ScSession = getEmptyScSession()
  private revision: number = 0
  private restoreTask: Promise<boolean> | undefined = undefined

  hasSession(): boolean {
    return this.session.hasToken()
  }

  loadLocalSession(): void {
    this.session.token = loadMigratedSecret('scToken')
    this.session.userId = preferencesUtil.getPreferencesValue('aust', 'scUserId', '') as string
    this.session.userName = preferencesUtil.getPreferencesValue('aust', 'scUserName', '') as string
    this.session.account = preferencesUtil.getPreferencesValue('aust', 'scAccount', '') as string
    this.session.autoLogin = loadMigratedSecret('scPassword').length > 0
  }

  logout(): void {
    this.revision++
    this.restoreTask = undefined
    this.session = getEmptyScSession()
    clearSecret('scPassword')
    clearSecret('scToken')
    preferencesUtil.delPreferencesValue('aust', 'scAccount')
    preferencesUtil.delPreferencesValue('aust', 'scUserId')
    preferencesUtil.delPreferencesValue('aust', 'scUserName')
  }

  private saveSession(password: string): void {
    if (!saveSecret('scToken', this.session.token)) {
      clearSecret('scToken')
    }
    this.session.autoLogin = password.length > 0 && saveSecret('scPassword', password)
    if (!this.session.autoLogin) {
      clearSecret('scPassword')
    }
    preferencesUtil.putPreferencesValue('aust', 'scUserId', this.session.userId)
    preferencesUtil.putPreferencesValue('aust', 'scUserName', this.session.userName)
    preferencesUtil.putPreferencesValue('aust', 'scAccount', this.session.account)
  }

  private buildHeader(token: string): Record<string, string> {
    const header: Record<string, string> = {}
    header['Content-Type'] = 'application/x-www-form-urlencoded'
    if (token) {
      header['Authorization'] = token
    }
    return header
  }

  private buildUrl(path: string, params: object): string {
    return SC_BASE_URL + path + '?params=' + encodeURIComponent(JSON.stringify(params))
  }

  // 统一请求，返回响应根对象；code!=0 抛 Error(msg)，10001 视为登录失效
  private async requestRoot(method: string, path: string, params: object,
    session: ScSession = this.session): Promise<object> {
    const current = this.session
    const token = session.token
    const option: http.HttpRequestOptions = {
      header: this.buildHeader(token),
      connectTimeout: 20000,
      readTimeout: 20000
    }
    let response: http.HttpResponse
    if (method === 'POST') {
      option.extraData = 'params=' + encodeURIComponent(JSON.stringify(params))
      response = await httpUtil.post(SC_BASE_URL + path, option)
    } else {
      response = await httpUtil.get(this.buildUrl(path, params), option)
    }
    if (current !== this.session || token !== session.token) {
      throw new Error('Session changed')
    }
    const text = response.result.toString()
    let root: object | undefined = undefined
    try {
      root = JSON.parse(text) as object
    } catch (_) {
      root = undefined
    }
    const checked = scObj(root)
    if (checked === undefined) {
      throw new Error('响应解析失败')
    }
    const code = scStr(scProp(checked, 'code'))
    if (code === '0' && response.responseCode >= 200 && response.responseCode < 300) {
      return checked
    }
    if (code === '10001' && path !== 'token') {
      session.token = ''
      if (session === this.session) {
        clearSecret('scToken')
      }
    }
    throw new Error(scFirstStr(checked, ['msg']))
  }

  private async requestData(method: string, path: string, params: object,
    session: ScSession = this.session): Promise<object> {
    const root = await this.requestRoot(method, path, params, session)
    const data = scObj(scProp(root, 'data'))
    if (data !== undefined) {
      return data
    }
    return new Object()
  }

  cancelLogin(): void {
    this.revision++
  }

  async login(account: string, password: string, autoLogin: boolean = false): Promise<boolean> {
    const revision = ++this.revision
    const request: ScLoginRequest = {
      schoolCode: SC_SCHOOL_ID,
      code: account,
      password: password
    }
    const next = getEmptyScSession()
    const root = await this.requestRoot('POST', 'token', request, next)
    if (revision !== this.revision) {
      return false
    }
    const token = scFirstStr(scProp(root, 'data'), ['access_token'])
    if (token.length === 0) {
      throw new Error('登录失败，未获取到凭证')
    }
    next.token = token
    next.account = account
    try {
      const empty: ScIdRequest = { id: '' }
      const infoData = await this.requestData('GET', 'student/user/my/info', empty, next)
      next.userId = scFirstStr(infoData, ['id'])
      next.userName = scFirstStr(infoData, ['name'])
    } catch (_) {
      // 资料暂时不可用时，仍可使用已通过认证的会话。
    }
    if (revision !== this.revision || !next.hasToken()) {
      return false
    }
    this.session = next
    this.saveSession(autoLogin ? password : '')
    return true
  }

  // 恢复登录态：本地 token 校验失败后用已存凭据自动重登
  async restoreSession(): Promise<boolean> {
    if (this.restoreTask) {
      return await this.restoreTask
    }
    const task = this.restoreSessionInner()
    this.restoreTask = task
    try {
      return await task
    } finally {
      if (this.restoreTask === task) {
        this.restoreTask = undefined
      }
    }
  }

  private async restoreSessionInner(): Promise<boolean> {
    const revision = this.revision
    this.loadLocalSession()
    if (this.session.hasToken()) {
      try {
        const empty: ScIdRequest = { id: '' }
        await this.requestData('GET', 'student/user/my/info', empty)
        return revision === this.revision && this.hasSession()
      } catch (_) {
        if (revision !== this.revision || this.hasSession()) {
          return revision === this.revision && this.hasSession()
        }
      }
    }
    const password = this.session.autoLogin ? loadMigratedSecret('scPassword') : ''
    if (this.session.account.trim().length > 0 && password) {
      try {
        return await this.login(this.session.account.trim(), password, true)
      } catch (e) {
        austLogger.addLog(SC_TAG, 'auto re-login failed', true)
        return false
      }
    }
    return false
  }

  async getUserInfo(): Promise<ScUserInfo | undefined> {
    try {
      const empty: ScIdRequest = { id: '' }
      const data = await this.requestData('GET', 'student/user/my/info', empty)
      return parseScUserInfo(data)
    } catch (e) {
      austLogger.addLog(SC_TAG, 'getUserInfo failed', true)
      return undefined
    }
  }

  async getAchievement(): Promise<ScAchievementDetail | undefined> {
    try {
      const empty: ScIdRequest = { id: '' }
      const data = await this.requestData('GET', 'student/achievement/detail-app', empty)
      const result = new ScAchievementDetail()
      const userRaw = scObj(scProp(data, 'user'))
      if (userRaw !== undefined) {
        result.user = parseScUserInfo(userRaw)
      }
      const tagsRaw = scArray(scProp(data, 'tags'))
      for (let i = 0; i < tagsRaw.length; i++) {
        const tag = new ScAchievementTag()
        tag.name = scFirstStr(tagsRaw[i], ['name'])
        tag.hours = scNum(scProp(tagsRaw[i], 'userValue'))
        tag.showText = scFirstStr(tagsRaw[i], ['showUserValue'])
        tag.minHours = scNum(scProp(tagsRaw[i], 'minHours'))
        result.tags.push(tag)
      }
      return result
    } catch (e) {
      austLogger.addLog(SC_TAG, 'getAchievement failed', true)
      return undefined
    }
  }

  async getTranscript(): Promise<ScTranscriptItem[] | undefined> {
    try {
      const request: ScTranscriptRequest = {
        pageNum: 1,
        pageSize: 20,
        scoreStatus: 0
      }
      const data = await this.requestData('GET', 'student/user/transcript', request)
      const result: ScTranscriptItem[] = []
      const list = scArray(scProp(data, 'list'))
      for (let i = 0; i < list.length; i++) {
        const item = new ScTranscriptItem()
        item.classifyName = scFirstStr(list[i], ['classifyName'])
        item.typeName = scFirstStr(list[i], ['name'])
        item.rtHours = scNum(scProp(list[i], 'rtHours'))
        item.rtScore = scNum(scProp(list[i], 'rtScore'))
        item.minHours = scNum(scProp(list[i], 'minHours'))
        item.minScore = scNum(scProp(list[i], 'minScore'))
        item.isQualified = scBool(scProp(list[i], 'isQualified'))
        result.push(item)
      }
      return result
    } catch (e) {
      austLogger.addLog(SC_TAG, 'getTranscript failed', true)
      return undefined
    }
  }

  // 活动广场列表；sortType: 1最热 2最新 3最快开始 4最高学时
  async getActivityList(sortType: number, status: string, search: string,
    classifyId: number, pageNum: number, pageSize: number): Promise<ScListResult | undefined> {
    const request: ScActivityListRequest = {
      search: search,
      pageNum: pageNum,
      pageSize: pageSize,
      sortType: sortType,
      classifyId: classifyId,
      status: status,
      level: 0,
      organizationName: '',
      fieldType: 'activity_iseErollment',
      keyWord: 'switch'
    }
    try {
      const data = await this.requestData('GET', 'page/activity/list', request)
      return this.parseListResult(data, pageNum, pageSize)
    } catch (e) {
      austLogger.addLog(SC_TAG, 'getActivityList failed', true)
      return undefined
    }
  }

  // 我的活动列表；status 传状态集合，如 SC_STATUS_MY_ALL
  async getMyActivityList(status: string, pageNum: number, pageSize: number): Promise<ScListResult | undefined> {
    const request: ScMyActivityListRequest = {
      pageNum: pageNum,
      pageSize: pageSize,
      applyStatus: '',
      status: status,
      queryType: ''
    }
    try {
      const data = await this.requestData('GET', 'activity/my-list', request)
      return this.parseListResult(data, pageNum, pageSize)
    } catch (e) {
      austLogger.addLog(SC_TAG, 'getMyActivityList failed', true)
      return undefined
    }
  }

  private parseListResult(data: object, pageNum: number, pageSize: number): ScListResult {
    const result = new ScListResult()
    result.total = scNum(scProp(data, 'total'))
    result.pageNum = scNum(scProp(data, 'pageNum')) > 0 ? scNum(scProp(data, 'pageNum')) : pageNum
    result.pageSize = scNum(scProp(data, 'pageSize')) > 0 ? scNum(scProp(data, 'pageSize')) : pageSize
    const list = scArray(scProp(data, 'list'))
    for (let i = 0; i < list.length; i++) {
      result.list.push(parseScActivityItem(list[i]))
    }
    return result
  }

  async getActivityDetail(id: string): Promise<ScActivityDetail | undefined> {
    try {
      const request: ScIdRequest = { id: id }
      const data = await this.requestData('GET', 'activity/detail/participant', request)
      const detail = parseScActivityDetail(data)
      return detail.id === id ? detail : undefined
    } catch (e) {
      austLogger.addLog(SC_TAG, 'getActivityDetail failed', true)
      return undefined
    }
  }

  async getPendingWork(pageNum: number, pageSize: number): Promise<ScListResult> {
    const request: ScPageRequest = { pageNum: pageNum, pageSize: pageSize }
    const data = await this.requestData('GET', 'activity/submit/homework/list', request)
    if (!Array.isArray(scProp(data, 'list'))) {
      throw new Error('Invalid assignment list')
    }
    return this.parseListResult(data, pageNum, pageSize)
  }

  async getWork(id: string): Promise<ScWork> {
    const request: ScActivityRequest = { activityId: id }
    const data = await this.requestData('GET', 'activity/query/work_3_0_1', request)
    const text = scProp(data, 'introduce')
    const files = scProp(data, 'attachment')
    const work = new ScWork()
    work.attachment = parseAttachments(data)
    // 防止异常响应在修改时覆盖原作业和附件。
    if (scFirstStr(data, ['activityId']) !== id || typeof text !== 'string' ||
      (Array.isArray(files) && files.length !== work.attachment.length) ||
      work.attachment.some((file: ScAttachment) => !file.url) ||
      (!work.attachment.length && scFirstStr(data, ['attachUrls']))) {
      throw new Error('Incomplete assignment')
    }
    work.introduce = text
    return work
  }

  async submitWork(id: string, text: string, files: ScAttachment[], uploads: ScUpload[]): Promise<ScActionResult> {
    const current = this.session
    if (!current.hasToken() || !id || !text.trim() || text.length > 300 || files.length + uploads.length > 9) {
      return new ScActionResult(false, '')
    }
    let attachments = files.slice()
    if (uploads.length) {
      const data = await this.requestData('GET', 'common/aliyun/sts/assume-role', new Object())
      const added = await uploadScFiles(uploads, scFirstStr(data, ['accessKeyId']),
        scFirstStr(data, ['accessKeySecret']), scFirstStr(data, ['accessSecurityToken']))
      attachments = attachments.concat(added)
    }
    if (current !== this.session || !current.hasToken()) {
      return new ScActionResult(false, '')
    }
    const request: ScHomeworkRequest = { activityId: id, introduce: text, attachment: attachments }
    try {
      await this.requestRoot('POST', 'activity/submit/work_3_0_1', request, current)
      return new ScActionResult(true, '')
    } catch (e) {
      return new ScActionResult(false, e instanceof Error ? e.message : '')
    }
  }

  async getNotices(id: string, page: number): Promise<ScNoticePage> {
    const request: ScNoticeRequest = { activityId: id, pageNum: page, pageSize: 20 }
    const data = await this.requestData('GET', 'activity/noticeList', request)
    const result = new ScNoticePage()
    result.list = scArray(scProp(data, 'list')).map((raw: object) => {
      const item = new ScNotice()
      item.content = scFirstStr(raw, ['content'])
      item.ctime = scNum(scProp(raw, 'ctime'))
      return item
    })
    result.more = result.list.length > 0 && page * 20 < scNum(scProp(data, 'total'))
    return result
  }

  async getAttendance(id: string): Promise<ScAttendance[]> {
    const current = this.session
    const user = current.userId || (await this.getUserInfo())?.id
    if (!user || current !== this.session) {
      throw new Error('Missing participant')
    }
    const request: ScHistoryRequest = { activityId: id, userId: user }
    const root = await this.requestRoot('POST', 'activity/sign/one/list', request, current)
    const data = scProp(root, 'data')
    if (!Array.isArray(data)) {
      throw new Error('Invalid attendance')
    }
    return scArray(data).map((raw: object) => {
      const item = new ScAttendance()
      item.type = scNum(scProp(raw, 'type'))
      item.signTime = scNum(scProp(raw, 'signTime'))
      item.isSupplement = scBool(scProp(raw, 'isSupplement'))
      return item
    })
  }

  async enrollActivity(id: string): Promise<ScActionResult> {
    const request: ScIdRequest = { id: id }
    try {
      await this.requestData('POST', 'activity/enroll/person', request)
      return new ScActionResult(true, '')
    } catch (e) {
      return new ScActionResult(false, e instanceof Error ? e.message : '报名失败')
    }
  }

  async cancelEnrollActivity(id: string, applyInfo: string): Promise<ScActionResult> {
    const request: ScCancelEnrollRequest = { id: id, applyInfo: applyInfo }
    try {
      await this.requestData('POST', 'activity/enroll/cancel/person', request)
      return new ScActionResult(true, '')
    } catch (e) {
      return new ScActionResult(false, e instanceof Error ? e.message : '取消报名失败')
    }
  }

  // 扫码签到/签退：参数取自扫描到的二维码内容
  async signInOut(activityId: string, userId: string, type: string, sp: string): Promise<ScActionResult> {
    const request: ScSignInOutRequest = {
      id: activityId,
      userId: userId,
      type: type,
      sp: sp
    }
    try {
      await this.requestData('POST', 'activity/sign/in-out', request)
      return new ScActionResult(true, '')
    } catch (e) {
      return new ScActionResult(false, e instanceof Error ? e.message : '签到失败')
    }
  }
}

// 解析扫描到的 qutuo:// 签到二维码
// 与网页端一致：内容形如 qutuo://sign?activityId=..&userId=..&sp=..[&isSignIn=..]?yiban=yiban_scan_result
// type 判定保持网页端大小写敏感逻辑：包含小写 "sign" 为 2，否则包含 "waitSign" 为 1
export function parseScScanValue(text: string): ScScanInfo | undefined {
  const raw = (text || '').trim()
  if (!raw.startsWith('qutuo://')) {
    return undefined
  }
  const queryIndex = raw.indexOf('?')
  if (queryIndex < 0) {
    return undefined
  }
  const query = raw.substring(queryIndex + 1)
    .replace('?yiban=yiban_scan_result', '')
    .replace('&yiban=yiban_scan_result', '')
  const info = new ScScanInfo()
  const pairs = query.split('&')
  for (let i = 0; i < pairs.length; i++) {
    const pair = pairs[i]
    const eq = pair.indexOf('=')
    const key = eq >= 0 ? pair.substring(0, eq) : pair
    const value = eq >= 0 ? pair.substring(eq + 1) : ''
    if (key === 'activityId') {
      info.activityId = value
    } else if (key === 'userId') {
      info.userId = value
    } else if (key === 'sp') {
      info.sp = value
    } else if (key === 'isSignIn') {
      info.isSignIn = value
    }
  }
  if (info.activityId.trim().length === 0) {
    return undefined
  }
  if (raw.indexOf('sign') >= 0) {
    info.type = '2'
  } else if (raw.indexOf('waitSign') >= 0) {
    info.type = '1'
  } else {
    info.type = ''
  }
  return info
}

export const scClient = new SecondClassClient();
