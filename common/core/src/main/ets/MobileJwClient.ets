import { buffer } from '@kit.ArkTS';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { austLogger } from 'austlogger';
import { httpUtil } from './HttpUtil';
import {
  MOBILE_JW_DEFAULT_SECRET,
  MOBILE_JW_SERVICE_BASE,
  MOBILE_JW_STUDENT_PREFIX,
  MobileJwBizTypeInfo,
  MobileJwCheckTokenResponse,
  MobileJwCoursePlanResponse,
  MobileJwCourseTableItem,
  MobileJwCourseUnitItem,
  MobileJwEnvelope,
  MobileJwExamTaskItem,
  MobileJwGradeResponse,
  MobileJwLoginResponse,
  MobileJwLoginUserInfo,
  MobileJwMaxUnitResponse,
  MobileJwParam,
  MobileJwRoomCampus,
  MobileJwRoomOccupancyDay,
  MobileJwSemesterResponse,
  MobileJwSession,
  MobileJwUserDetailGroup,
  getEmptyMobileJwSession
} from './MobileJwTypes';

export class MobileJwClient {
  private bytesToHex(bytes: Uint8Array): string {
    let result = '';
    for (let i = 0; i < bytes.length; i++) {
      const hex = bytes[i].toString(16);
      result += hex.length === 1 ? '0' + hex : hex;
    }
    return result;
  }

  private async md5Upper(text: string): Promise<string> {
    const md = cryptoFramework.createMd('MD5');
    const source = buffer.from(text, 'utf-8');
    const sourceBlob: cryptoFramework.DataBlob = {
      data: new Uint8Array(source.buffer)
    };
    await md.update(sourceBlob);
    const digest = await md.digest();
    return this.bytesToHex(digest.data).toUpperCase();
  }

  private base64Encode(text: string): string {
    return buffer.from(text, 'utf-8').toString('base64');
  }

  private base64Decode(text: string): string {
    return buffer.from(text, 'base64').toString('utf-8');
  }

  private cloneAndSortParams(params: MobileJwParam[]): MobileJwParam[] {
    const copied: MobileJwParam[] = [];
    for (let i = 0; i < params.length; i++) {
      copied.push(new MobileJwParam(params[i].key, params[i].value));
    }
    copied.sort((left: MobileJwParam, right: MobileJwParam): number => {
      if (left.key === right.key) {
        return 0;
      }
      return left.key < right.key ? -1 : 1;
    });
    return copied;
  }

  private async buildSignedBody(secret: string, params: MobileJwParam[]): Promise<string> {
    const timestamp = Date.now();
    const random = Math.floor(100000 * Math.random());
    const sorted = this.cloneAndSortParams(params);
    let signSource = secret + '|';
    for (let i = 0; i < sorted.length; i++) {
      signSource += sorted[i].value + '|';
    }
    signSource += timestamp.toString() + '|' + random.toString();
    const sign = await this.md5Upper(signSource);
    const signed: MobileJwParam[] = [];
    for (let i = 0; i < params.length; i++) {
      signed.push(new MobileJwParam(params[i].key, params[i].value));
    }
    signed.push(new MobileJwParam('sign', sign));
    signed.push(new MobileJwParam('timestamp', timestamp.toString()));
    signed.push(new MobileJwParam('random', random.toString()));
    const sortedSigned = this.cloneAndSortParams(signed);
    let body = '';
    for (let i = 0; i < sortedSigned.length; i++) {
      body += '&' + sortedSigned[i].key + '=' + sortedSigned[i].value;
    }
    return body;
  }

  private async postBusiness(path: string, secret: string, params: MobileJwParam[], token: string): Promise<string | undefined> {
    try {
      const body = await this.buildSignedBody(secret, params);
      let headers: Record<string, string>;
      if (token.length > 0) {
        headers = {
          'Content-Type': 'application/x-www-form-urlencoded',
          'token': token
        };
      }
      else {
        headers = {
          'Content-Type': 'application/x-www-form-urlencoded'
        };
      }
      const response = await httpUtil.post(MOBILE_JW_SERVICE_BASE + path, {
        header: headers,
        extraData: body
      });
      const raw = response.result.toString();
      const envelope = JSON.parse(raw) as MobileJwEnvelope;
      const code = envelope.err_code ? envelope.err_code : '';
      if (response.responseCode !== 200 || code !== '00000') {
        const msgLen = envelope.err_msg ? envelope.err_msg.length : 0;
        austLogger.addLog('MobileJwClient', 'post failed path=' + path +
          ' status=' + response.responseCode.toString() + ' code=' + code + ' msgLen=' + msgLen.toString(), true);
        return undefined;
      }
      if (!envelope.business_data || envelope.business_data.length === 0) {
        return '';
      }
      return this.base64Decode(envelope.business_data);
    } catch (error) {
      austLogger.addLog('MobileJwClient', 'post exception path=' + path, true);
      return undefined;
    }
  }

  private parseNumber(text: string | undefined): number {
    const value = parseInt(text ? text : '0', 10);
    return Number.isFinite(value) ? value : 0;
  }

  private buildSession(data: MobileJwLoginResponse): MobileJwSession | undefined {
    const token = data.token ? data.token : '';
    const secret = data.secret ? data.secret : '';
    const userInfo: MobileJwLoginUserInfo | undefined = data.user_info;
    if (token.length === 0 || secret.length === 0 || !userInfo) {
      return undefined;
    }
    const bizInfos = userInfo.biz_type_infos ? userInfo.biz_type_infos : [];
    let bizTypeId = '';
    let bizTypeName = '';
    let campusId = '';
    if (bizInfos.length > 0) {
      bizTypeId = bizInfos[0].id ? bizInfos[0].id as string : '';
      bizTypeName = bizInfos[0].name ? bizInfos[0].name as string : '';
      campusId = bizInfos[0].campus_id ? bizInfos[0].campus_id as string : '';
    }
    const session = getEmptyMobileJwSession();
    session.token = token;
    session.dynamicSecret = secret;
    session.accessMethod = data.access_method ? data.access_method : '';
    session.identity = this.parseNumber(data.cur_identity);
    session.roleId = this.parseNumber(data.roleId);
    session.userCode = userInfo.user_code ? userInfo.user_code : '';
    session.userName = userInfo.user_name ? userInfo.user_name : '';
    session.gender = userInfo.gender ? userInfo.gender : '';
    session.birthday = userInfo.birthday ? userInfo.birthday : '';
    session.mobilePhone = userInfo.mobile_phone ? userInfo.mobile_phone : '';
    session.accountEmail = userInfo.account_email ? userInfo.account_email : '';
    session.departName = userInfo.depart_name ? userInfo.depart_name : '';
    session.bizTypeId = bizTypeId;
    session.bizTypeName = bizTypeName;
    session.campusId = campusId;
    session.loginAt = Date.now();
    return session;
  }

  needsLoginKey(): boolean {
    return MOBILE_JW_DEFAULT_SECRET.length === 0;
  }

  async login(account: string, password: string, inputKey: string = ''): Promise<MobileJwSession | undefined> {
    const key = MOBILE_JW_DEFAULT_SECRET || inputKey.trim();
    if (key.length === 0) {
      return undefined;
    }
    const params: MobileJwParam[] = [
      new MobileJwParam('user_code', account),
      new MobileJwParam('passwd', this.base64Encode(password))
    ];
    const text = await this.postBusiness('/login', key, params, '');
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    const data = this.parseResponse<MobileJwLoginResponse>(text);
    return data ? this.buildSession(data) : undefined;
  }

  async checkToken(session: MobileJwSession): Promise<boolean | undefined> {
    if (session.token.length === 0 || session.dynamicSecret.length === 0) {
      return false;
    }
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token)
    ];
    const text = await this.postBusiness('/check-token', session.dynamicSecret, params, session.token);
    if (!text) {
      return undefined;
    }
    const data = this.parseResponse<MobileJwCheckTokenResponse>(text);
    return data?.valid;
  }

  private parseResponse<T>(text: string): T | undefined {
    try {
      return JSON.parse(text) as T;
    } catch (_) {
      austLogger.addLog('MobileJwClient', 'Invalid business response', true);
      return undefined;
    }
  }

  async getSemesters(session: MobileJwSession): Promise<MobileJwSemesterResponse | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('biz_type_id', session.bizTypeId)
    ];
    const text = await this.postBusiness('/common/get-semester', session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwSemesterResponse>(text);
  }

  async getBizTypes(session: MobileJwSession): Promise<MobileJwBizTypeInfo[] | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('identity', session.identity.toString())
    ];
    const text = await this.postBusiness('/common/get-biz-types', session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwBizTypeInfo[]>(text);
  }

  async getMaxUnit(session: MobileJwSession): Promise<MobileJwMaxUnitResponse | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('biz_type_id', session.bizTypeId)
    ];
    const text = await this.postBusiness('/course/schedule/get-max-unit', session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwMaxUnitResponse>(text);
  }

  async getCourseUnits(session: MobileJwSession, semesterId: string): Promise<MobileJwCourseUnitItem[] | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('semester_id', semesterId),
      new MobileJwParam('biz_type_id', session.bizTypeId),
      new MobileJwParam('campus_id', session.campusId ? session.campusId : '')
    ];
    const text = await this.postBusiness('/time/setting/course-unit', session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwCourseUnitItem[]>(text);
  }

  async getRoomBorrowMaxUnit(session: MobileJwSession, semesterId: string): Promise<MobileJwMaxUnitResponse | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('semester_id', semesterId),
      new MobileJwParam('campus_id', session.campusId ? session.campusId : '')
    ];
    const text = await this.postBusiness('/room/borrow/apply/max-unit', session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwMaxUnitResponse>(text);
  }

  async getCampusBuildings(session: MobileJwSession): Promise<MobileJwRoomCampus[] | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token)
    ];
    const text = await this.postBusiness('/room/borrow/campus/building/search', session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwRoomCampus[]>(text);
  }

  async getRoomOccupancy(session: MobileJwSession, date: string, buildingId: string): Promise<MobileJwRoomOccupancyDay[] | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('start_date', date),
      new MobileJwParam('end_date', date),
      new MobileJwParam('building_id', buildingId)
    ];
    const text = await this.postBusiness('/room/borrow/occupancy/search', session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwRoomOccupancyDay[]>(text);
  }

  async getCourseTables(session: MobileJwSession, semesterId: string, startDate: string, endDate: string): Promise<MobileJwCourseTableItem[] | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('semester_id', semesterId),
      new MobileJwParam('biz_type_id', session.bizTypeId),
      new MobileJwParam('start_date', startDate),
      new MobileJwParam('end_date', endDate)
    ];
    const text = await this.postBusiness(MOBILE_JW_STUDENT_PREFIX + '/course/schedule/get-course-tables',
      session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwCourseTableItem[]>(text);
  }

  async getGrades(session: MobileJwSession): Promise<MobileJwGradeResponse | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('biz_type_id', session.bizTypeId),
      new MobileJwParam('kind', 'all')
    ];
    const text = await this.postBusiness(MOBILE_JW_STUDENT_PREFIX + '/exam/grade/get-grades',
      session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwGradeResponse>(text);
  }

  async getCoursePlan(session: MobileJwSession): Promise<MobileJwCoursePlanResponse | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('biz_type_id', session.bizTypeId)
    ];
    const text = await this.postBusiness(MOBILE_JW_STUDENT_PREFIX + '/course/plan/my-plan',
      session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwCoursePlanResponse>(text);
  }

  async getExamTasks(session: MobileJwSession, semesterId: string): Promise<MobileJwExamTaskItem[] | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('biz_type_id', session.bizTypeId),
      new MobileJwParam('semester_id', semesterId)
    ];
    const text = await this.postBusiness(MOBILE_JW_STUDENT_PREFIX + '/exam/schedule/lesson/get-exam-tasks',
      session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwExamTaskItem[]>(text);
  }

  async getUserDetail(session: MobileJwSession): Promise<MobileJwUserDetailGroup[] | undefined> {
    const params: MobileJwParam[] = [
      new MobileJwParam('token', session.token),
      new MobileJwParam('biz_type_id', session.bizTypeId)
    ];
    const text = await this.postBusiness(MOBILE_JW_STUDENT_PREFIX + '/user/detail',
      session.dynamicSecret, params, session.token);
    if (text === undefined || text.length === 0) {
      return undefined;
    }
    return this.parseResponse<MobileJwUserDetailGroup[]>(text);
  }
}

export const mobileJwClient = new MobileJwClient();
