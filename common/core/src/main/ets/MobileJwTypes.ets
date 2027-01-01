import type { UserInfo } from './Interfaces';

export { MOBILE_JW_DEFAULT_SECRET } from './LocalJwConfig';
export const MOBILE_JW_SERVICE_BASE: string = 'https://jwglyd.aust.edu.cn/app-ws/ws/app-service';
export const MOBILE_JW_STUDENT_PREFIX: string = '/student';

export class MobileJwParam {
  key: string = '';
  value: string = '';

  constructor(key: string, value: string) {
    this.key = key;
    this.value = value;
  }
}

export interface MobileJwEnvelope {
  err_code?: string;
  err_msg?: string;
  business_data?: string;
}

export interface MobileJwBizTypeInfo {
  id?: string;
  name?: string;
  campus_id?: string;
}

export interface MobileJwRoleInfo {
  roleId?: number;
  roleName?: string;
  identity?: number;
}

export interface MobileJwLoginUserInfo {
  user_code?: string;
  user_name?: string;
  gender?: string;
  birthday?: string;
  ancestral_addr?: string;
  mobile_phone?: string;
  account_email?: string;
  depart_name?: string;
  biz_type_infos?: MobileJwBizTypeInfo[];
}

export interface MobileJwLoginResponse {
  access_method?: string;
  cur_identity?: string;
  identitys?: string;
  login_status?: string;
  roleId?: string;
  roleIds?: string;
  role_info?: MobileJwRoleInfo[];
  secret?: string;
  token?: string;
  user_info?: MobileJwLoginUserInfo;
}

export interface MobileJwSession {
  token: string;
  dynamicSecret: string;
  accessMethod: string;
  identity: number;
  roleId: number;
  userCode: string;
  userName: string;
  gender: string;
  birthday: string;
  mobilePhone: string;
  accountEmail: string;
  departName: string;
  bizTypeId: string;
  bizTypeName: string;
  campusId: string;
  currentSemesterId: string;
  loginAt: number;
}

export interface MobileJwCheckTokenResponse {
  valid?: boolean;
}

export interface MobileJwSemesterItem {
  code?: string;
  end_date?: string;
  id?: string;
  name?: string;
  season?: string;
  start_date?: string;
  week_start_day?: number;
  year?: string;
}

export interface MobileJwSemesterResponse {
  cur_semester_id?: string;
  semesters?: MobileJwSemesterItem[];
}

export interface MobileJwNamedItem {
  id?: string;
  name?: string;
  teacher_name?: string;
  room_name?: string;
}

export interface MobileJwCourseTableItem {
  course_code?: string;
  course_name?: string;
  date?: string;
  end_time?: string;
  end_unit?: number;
  lesson_id?: number;
  lesson_no?: string;
  rooms?: MobileJwNamedItem[];
  start_time?: string;
  start_unit?: number;
  teachclass_std_count?: number;
  teachers?: MobileJwNamedItem[];
  weeks?: string;
  weekstate?: string;
}

export interface MobileJwMaxUnitResponse {
  max_unit?: number;
}

export interface MobileJwCourseUnitItem {
  end_time?: string;
  name?: string;
  start_time?: string;
}

export interface MobileJwRoomBuilding {
  code?: string;
  id?: string;
  name?: string;
}

export interface MobileJwRoomCampus {
  buildings?: MobileJwRoomBuilding[];
  code?: string;
  id?: string;
  name?: string;
}

export interface MobileJwRoomOccupancyRoom {
  building_code?: string;
  building_name?: string;
  campus_code?: string;
  campus_name?: string;
  capacity?: string | number;
  code?: string;
  floor?: string | number;
  id?: string;
  name?: string;
  occupy_units?: string;
  room_capacity?: string | number;
  room_code?: string;
  room_id?: string;
  room_name?: string;
  room_type?: string;
  type?: string;
}

export interface MobileJwRoomOccupancyDay {
  date?: string;
  max_unit?: number;
  rooms?: MobileJwRoomOccupancyRoom[];
}

export interface MobileJwExamGradeItem {
  type?: string;
  score_text?: string;
  passed?: string;
}

export interface MobileJwGradeLesson {
  id?: string;
  course_name?: string;
  course_credit?: string;
  course_gp?: string;
  score_text?: string;
  passed?: string;
  exam_grades?: MobileJwExamGradeItem[];
}

export interface MobileJwSemesterGrade {
  code?: string;
  id?: string;
  lessons?: MobileJwGradeLesson[];
  semester_credits?: string;
  semester_gp?: string;
}

export interface MobileJwGradeResponse {
  semester_lessons?: MobileJwSemesterGrade[];
  total_credits?: string;
  total_gp?: string | number;
}

export interface MobileJwCoursePlanCourse {
  compulsory?: boolean;
  course_code?: string;
  course_name?: string;
  credits?: number;
  id?: string;
  period?: number;
  remark?: string;
}

export interface MobileJwCoursePlanGroup {
  course_type_name?: string;
  credits?: number;
  id?: string;
  name?: string;
  plan_course_groups?: MobileJwCoursePlanGroup[];
  plan_courses?: MobileJwCoursePlanCourse[];
  remark?: string;
}

export interface MobileJwCoursePlanResponse {
  name?: string;
  plan_type?: string;
  plan_course_groups?: MobileJwCoursePlanGroup[];
}

export interface MobileJwExamTaskItem {
  course_code?: string;
  course_name?: string;
  date?: string;
  exam_task_id?: string;
  exam_type?: number;
  exam_type_name?: string;
  finished?: boolean;
  lesson_id?: number;
  lesson_no?: string;
  place_name?: string;
  time_end?: string;
  time_start?: string;
}

export interface MobileJwUserDetailItem {
  title?: string;
  content?: string;
  type?: string;
}

export interface MobileJwUserDetailGroup {
  title?: string;
  content?: MobileJwUserDetailItem[];
}

export function getEmptyMobileJwSession(): MobileJwSession {
  return {
    token: '',
    dynamicSecret: '',
    accessMethod: '',
    identity: 0,
    roleId: 0,
    userCode: '',
    userName: '',
    gender: '',
    birthday: '',
    mobilePhone: '',
    accountEmail: '',
    departName: '',
    bizTypeId: '',
    bizTypeName: '',
    campusId: '',
    currentSemesterId: '',
    loginAt: 0
  };
}

export function mobileJwSessionToUserInfo(session: MobileJwSession): UserInfo {
  return {
    id: session.userCode,
    name: session.userName,
    studentId: session.userCode,
    college: session.departName,
    major: '',
    grade: '',
    class: '',
    xss: {}
  };
}
