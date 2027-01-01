
export interface UserInfo {
  id: string | undefined
  name: string | undefined
  studentId: string | undefined
  college: string | undefined
  major: string | undefined
  grade: string | undefined
  class: string | undefined
  xss: Record<string, string>
}

export function getEmptyUserInfo(): UserInfo {
  return {
    id: undefined,
    name: undefined,
    studentId: undefined,
    college: undefined,
    major: undefined,
    grade: undefined,
    class: undefined,
    xss: {}
  }
}

export interface UserProfileDetail {
  name: string
  englishName: string
  gender: string
  studentId: string
  college: string
  major: string
  grade: string
  class: string
  schoolSystem: string
  educationLevel: string
  studyForm: string
  studentStatus: string
  isRegistered: string
  isOnCampus: string
  campus: string
  enrollmentDate: string
  graduationDate: string
  statusEffectiveDate: string
}

export function getEmptyUserProfileDetail(): UserProfileDetail {
  return {
    name: '',
    englishName: '',
    gender: '',
    studentId: '',
    college: '',
    major: '',
    grade: '',
    class: '',
    schoolSystem: '',
    educationLevel: '',
    studyForm: '',
    studentStatus: '',
    isRegistered: '',
    isOnCampus: '',
    campus: '',
    enrollmentDate: '',
    graduationDate: '',
    statusEffectiveDate: ''
  }
}

export interface NoticeItem {
  id: string
  title: string
  context: string
  time: string
}

export interface ExamItem {
  subject: string
  date: string
  time: string
  local: string
  type: string
  isOverdue: boolean
}

export interface ScoreItem {
  id: string
  subject: string
  term: string
  subjectType: string
  score: string
  gradePoint: string
  examType: string
  lessonType: string
  ranking: number[]
  notes: string
  credit: number
}

export interface ScoreGroup {
  term: string
  list: ScoreItem[]
}

export interface LessonTimeItem {
  start: string
  end: string
  index: string
  subIndex: string
  name: string
}

export interface FreeRoomBuilding {
  id: string
  code: string
  name: string
  campusId: string
  campusName: string
}

export interface FreeRoomFilterData {
  buildings: FreeRoomBuilding[]
  timeTable: LessonTimeItem[]
  maxUnit: number
}

export interface FreeRoomQuery {
  date: string
  startUnit: number
  endUnit: number
  buildingId: string
  roomName: string
}

export interface FreeRoomItem {
  id: string
  name: string
  buildingName: string
  campusName: string
  floor: string
  capacity: string
  roomType: string
  roomCode: string
  occupyUnits: string
  startUnit: number
  endUnit: number
}

export interface LessonWeek {
  startDate: number
  week: number
}

export interface LessonItem {
  name: string
  teacher: string
  week: number[]
  classroom: string
  startClass: number
  endClass: number
  weekday: number
  ignore: boolean
}

export interface TermInfo{
  academicYear: string
  semester: string
}

export interface AcademicInfo{
  totalCredit: number
  credit: number
  totalSubject: number
  subject: number
  remainingCredit: number
  remainingSubject: number
  completedModuleCount: number
  totalModuleCount: number
  progressPercent: number
  gpa: number
  gpaTotalRank: number
  gpaRank: number
  auditResult: string
  auditTime: string
  auditRemark: string
  moduleItems: AcademicModuleItem[]
}

export interface AcademicCourseDetail {
  id: string
  courseCode: string
  subject: string
  requiredCredit: number
  earnedCredit: number
  score: string
  passText: string
  passed: boolean
  notes: string
}

export interface AcademicModuleItem {
  title: string
  parentTitle: string
  totalCredit: number
  completedCredit: number
  remainingCredit: number
  remainingSubject: number
  isTopLevel: boolean
  courses: AcademicCourseDetail[]
}

export interface LessonData{
  timeTable: LessonTimeItem[]
  lessons: LessonItem[]
  firstDay: number
  weekCount?: number
}

export interface ScheduleSnapshot {
  owner: string
  semesterId: string
  lastSync: number
  schedule?: LessonData
  today?: LessonData
  todayAt?: number
}

export interface WeeksAndClassroom {
  classroom: string
  weeks: number[]
}

export interface ExperimentItem {
  name: string
  time: string
  classroom: string
  teacher: string
  seatNumber: string
}

export interface ExperimentGroup {
  name: string
  list: ExperimentItem[]
}

export interface EvaluateItem {
  courseName: string
  surveyLink: string
  surveyCompleted: boolean
  evaluateLink: string
  evaluateCompleted: boolean
}

export interface FormDataBodyResult {
  body: ArrayBuffer;
  contentType: string;
}

export interface LessonItemCard {
  name: string
  classroom: string
  startTime: string
  endTime: string
}
