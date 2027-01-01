import { preferencesUtil } from "preference";
import { austLogger } from "austlogger";
import { httpUtil } from "./HttpUtil";
import { AustEndpoints } from "./AustEndpoints";
import { getEmptyUserInfo, getEmptyUserProfileDetail } from "./Interfaces";
import type { UserInfo, UserProfileDetail, TermInfo, AcademicInfo, AcademicCourseDetail, AcademicModuleItem, NoticeItem, LessonData, ScoreItem, ExamItem, ExperimentItem, ScoreGroup, ExperimentGroup, EvaluateItem, FormDataBodyResult, LessonItem, LessonTimeItem, FreeRoomBuilding, FreeRoomFilterData, FreeRoomItem, FreeRoomQuery } from "./Interfaces";
import { buffer } from "@kit.ArkTS";
import { mobileJwClient } from "./MobileJwClient";
import { getEmptyMobileJwSession, mobileJwSessionToUserInfo } from "./MobileJwTypes";
import type { MobileJwBizTypeInfo, MobileJwCoursePlanCourse, MobileJwCoursePlanGroup, MobileJwCoursePlanResponse, MobileJwCourseTableItem, MobileJwCourseUnitItem, MobileJwExamTaskItem, MobileJwGradeLesson, MobileJwGradeResponse, MobileJwNamedItem, MobileJwRoomCampus, MobileJwRoomOccupancyDay, MobileJwRoomOccupancyRoom, MobileJwSemesterItem, MobileJwSemesterResponse, MobileJwSession, MobileJwUserDetailGroup, MobileJwUserDetailItem } from "./MobileJwTypes";
import { cachedSchedule } from './Tools';
import { getAutoLoginKey, getAutoLoginPassword, loadMobileSession, removeMobileSession, setAutoLoginPassword, storeMobileSession } from './MobileLoginStore';

@ObservedV2
export class UserData {
    @Trace
    cookies: string = '';
    @Trace
    userInfo: UserInfo = getEmptyUserInfo();
    @Trace
    mobileLoggedIn: boolean = false;
    @Trace
    mobileSession: MobileJwSession = getEmptyMobileJwSession();
    @Trace scheduleRevision: number = 0;
    @Trace examRevision: number = 0;
    init() {
        this.cookies = preferencesUtil.getPreferencesValue('aust', 'cookies', '') as string;
        this.userInfo = preferencesUtil.getPreferencesValue('aust', 'userInfo', getEmptyUserInfo()) as UserInfo;
        this.mobileSession = loadMobileSession();
        this.mobileLoggedIn = this.mobileSession.token.trim().length > 0 && this.mobileSession.dynamicSecret.trim().length > 0;
    }
}
export const userData = new UserData();
interface AcademicPlanSummaryRow {
    title: string;
    parentTitle: string;
    totalCredit: number;
    completedCredit: number;
    remainingCredit: number;
    remainingSubject: number;
    isTopLevel: boolean;
    courses: AcademicCourseDetail[];
}
interface AcademicPlanCell {
    attrs: string;
    html: string;
    text: string;
}
interface AcademicPlanDetailCourse {
    id: string;
    courseCode: string;
    subject: string;
    requiredCredit: number;
    earnedCredit: number;
    scoreText: string;
    passText: string;
    notes: string;
}
interface StudyWeek {
    week: number;
    start: string;
    end: string;
}
interface MobileAcademicPlanStats {
    totalCredit: number;
    completedCredit: number;
    totalSubject: number;
    completedSubject: number;
    courses: AcademicCourseDetail[];
}
export class Network {
    private mobileRestoreTask: Promise<boolean> | undefined = undefined;

    private sessionRevision: number = 0;
    private semesters: MobileJwSemesterResponse | undefined = undefined;
    private semesterExpires: number = 0;
    private semesterTask: Promise<MobileJwSemesterResponse | undefined> | undefined = undefined;
    private lessonTask: Promise<LessonData | undefined> | undefined = undefined;
    private gradeTask: Promise<MobileJwGradeResponse | undefined> | undefined = undefined;
    private academicTask: Promise<AcademicInfo | undefined> | undefined = undefined;

    private invalidateRequests(): void {
        this.sessionRevision++;
        this.mobileRestoreTask = undefined;
        this.resetStudentRequests();
    }

    private resetStudentRequests(): void {
        this.semesters = undefined;
        this.semesterTask = undefined;
        this.lessonTask = undefined;
        this.gradeTask = undefined;
        this.academicTask = undefined;
    }

    hasLoggedIn(): boolean {
        return userData.mobileLoggedIn && userData.mobileSession.token.trim().length > 0;
    }

    private getUserInfoKey(info: UserInfo): string {
        const studentId = info.studentId ? info.studentId.trim() : '';
        if (studentId.length > 0) {
            return studentId;
        }
        const id = info.id ? info.id.trim() : '';
        return id;
    }

    private saveUserInfo(info: UserInfo): void {
        userData.userInfo = info;
        preferencesUtil.putPreferencesValue('aust', 'userInfo', info);
    }

    private getMobileSessionUserInfo(session: MobileJwSession): UserInfo {
        const summary = mobileJwSessionToUserInfo(session);
        const current = userData.userInfo;
        const merged = getEmptyUserInfo();
        const currentKey = this.getUserInfoKey(current);
        const summaryKey = this.getUserInfoKey(summary);
        if (currentKey.length === 0 || summaryKey.length === 0 || currentKey === summaryKey) {
            this.mergeUserInfo(merged, current);
        }
        this.mergeUserInfo(merged, summary);
        return merged;
    }

    private saveMobileSession(session: MobileJwSession): void {
        storeMobileSession(session);
        userData.mobileSession = session;
        this.saveUserInfo(this.getMobileSessionUserInfo(session));
        userData.mobileLoggedIn = true;
    }

    private clearMobileSession(): void {
        removeMobileSession();
        userData.mobileSession = getEmptyMobileJwSession();
        userData.mobileLoggedIn = false;
    }

    private clearStudentData(): void {
        userData.userInfo = getEmptyUserInfo();
        userData.cookies = '';
        for (const key of ['userInfo', 'examList', 'cookies', 'eamsBase', 'courseTableIds', 'courseTableSemesterId',
            'courseTableHtml', 'courseTableHtmlRaw', 'courseTableHtmlMeta']) {
            preferencesUtil.delPreferencesValue('aust', key);
        }
        for (const key of ['scheduleSnapshot', 'lessonList', 'timeTable', 'termStart', 'lessonDataVersion', 'lastSync', 'semesterId']) {
            preferencesUtil.delPreferencesValue('aust_lesson', key);
        }
        userData.scheduleRevision++;
        userData.examRevision++;
    }

    private async restoreLoginStateInner(revision: number): Promise<boolean> {
        if (this.hasLoggedIn()) {
            const stored = userData.mobileSession;
            const valid = await mobileJwClient.checkToken(stored);
            if (revision !== this.sessionRevision) {
                return false;
            }
            // 断网或响应异常时保留本地状态，仅明确失效的会话需要重新认证。
            if (valid !== false) {
                if (valid && (!stored.bizTypeId || !stored.campusId)) {
                    await this.fillMobileBizType(stored);
                    if (revision !== this.sessionRevision) {
                        return false;
                    }
                }
                return true;
            }
            this.resetStudentRequests();
            this.clearMobileSession();
        }
        if (!preferencesUtil.getPreferencesValue('aust', 'autoLogin', false)) {
            return false;
        }
        const account = preferencesUtil.getPreferencesValue('aust', 'account', '') as string;
        const password = getAutoLoginPassword();
        if (!account.trim() || !password || revision !== this.sessionRevision) {
            return false;
        }
        return this.authenticate(account.trim(), password, revision, this.needsMobileJwKey() ? getAutoLoginKey() : '');
    }

    async restoreLoginState(): Promise<boolean> {
        if (this.mobileRestoreTask) {
            return this.mobileRestoreTask;
        }
        const task = this.restoreLoginStateInner(this.sessionRevision);
        this.mobileRestoreTask = task;
        try {
            return await task;
        } finally {
            if (this.mobileRestoreTask === task) {
                this.mobileRestoreTask = undefined;
            }
        }
    }

    needsMobileJwKey(): boolean {
        return mobileJwClient.needsLoginKey();
    }

    private async authenticate(account: string, password: string, revision: number, loginKey: string): Promise<boolean> {
        const session = await mobileJwClient.login(account, password, loginKey);
        if (!session || revision !== this.sessionRevision) {
            return false;
        }
        if (!session.bizTypeId || !session.campusId) {
            await this.fillMobileBizType(session);
        }
        if (revision !== this.sessionRevision) {
            return false;
        }
        const lastStudent = this.getUserInfoKey(userData.userInfo);
        const lastAccount = preferencesUtil.getPreferencesValue('aust', 'account', '') as string;
        if ((lastStudent && lastStudent !== session.userCode) || (lastAccount && lastAccount !== account)) {
            this.clearStudentData();
        }
        preferencesUtil.putPreferencesValue('aust', 'account', account);
        this.saveMobileSession(session);
        return true;
    }

    async loginMobileJw(account: string, password: string, autoLogin: boolean = false, loginKey: string = ''): Promise<boolean> {
        this.invalidateRequests();
        const revision = this.sessionRevision;
        const key = this.needsMobileJwKey() ? loginKey.trim() : '';
        const success = await this.authenticate(account.trim(), password, revision, key);
        if (success && revision === this.sessionRevision) {
            setAutoLoginPassword(autoLogin ? password : '', autoLogin ? key : '');
            return true;
        }
        return false;
    }

    cancelLogin(): void {
        this.invalidateRequests();
    }

    disableAutoLogin(): void {
        setAutoLoginPassword('');
        if (this.mobileRestoreTask) {
            this.invalidateRequests();
        }
    }

    logoutMobileJw(): void {
        this.invalidateRequests();
        this.disableAutoLogin();
        this.clearMobileSession();
        this.clearStudentData();
        preferencesUtil.delPreferencesValue('aust', 'account');
    }

    private async ensureMobileSession(): Promise<MobileJwSession | undefined> {
        if (this.mobileRestoreTask || !this.hasLoggedIn()) {
            await this.restoreLoginState();
        }
        return this.hasLoggedIn() ? userData.mobileSession : undefined;
    }

    private async fillMobileBizType(session: MobileJwSession): Promise<MobileJwSession> {
        const bizTypes = await mobileJwClient.getBizTypes(session);
        if (bizTypes && bizTypes.length > 0) {
            const first: MobileJwBizTypeInfo = bizTypes[0];
            if (first.id && first.id.trim().length > 0) {
                session.bizTypeId = first.id;
            }
            if (first.name && first.name.trim().length > 0) {
                session.bizTypeName = first.name;
            }
            if (first.campus_id && first.campus_id.trim().length > 0) {
                session.campusId = first.campus_id;
            }
        }
        return session;
    }

    private getMobileCurrentSemester(semesters: MobileJwSemesterResponse): MobileJwSemesterItem | undefined {
        const list = Array.isArray(semesters.semesters) ? semesters.semesters : [];
        const currentId = semesters.cur_semester_id ? semesters.cur_semester_id : '';
        for (let i = 0; i < list.length; i++) {
            if (currentId && list[i].id === currentId) {
                return list[i];
            }
        }
        const today = this.formatMobileDate(new Date());
        return list.find((item: MobileJwSemesterItem) => !!item.start_date && !!item.end_date &&
            item.start_date <= today && today <= item.end_date);
    }

    private parseMobileDate(date: string): Date | undefined {
        const text = (date || '').trim();
        const matched = /^(\d{4})-(\d{2})-(\d{2})$/.exec(text);
        if (!matched || !matched[1] || !matched[2] || !matched[3]) {
            return undefined;
        }
        const dateValue = new Date(Number(matched[1]), Number(matched[2]) - 1, Number(matched[3]));
        return this.formatMobileDate(dateValue) === text ? dateValue : undefined;
    }

    private formatMobileDate(date: Date): string {
        const y = date.getFullYear().toString();
        const m = (date.getMonth() + 1).toString().padStart(2, '0');
        const d = date.getDate().toString().padStart(2, '0');
        return y + '-' + m + '-' + d;
    }

    private addMobileDays(date: Date, days: number): Date {
        const next = new Date(date.getTime());
        next.setDate(next.getDate() + days);
        return next;
    }

    private getMobileWeekday(dateText: string): number {
        const date = this.parseMobileDate(dateText);
        if (!date) {
            return 0;
        }
        const day = date.getDay();
        return day === 0 ? 6 : day - 1;
    }

    private joinMobileNames(list: MobileJwNamedItem[] | undefined): string {
        if (!list || list.length === 0) {
            return '';
        }
        const names: string[] = [];
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            let name = item.name ? item.name : '';
            if (name.length === 0 && item.teacher_name) {
                name = item.teacher_name;
            }
            if (name.length === 0 && item.room_name) {
                name = item.room_name;
            }
            if (name.trim().length > 0) {
                names.push(name.trim());
            }
        }
        return names.join(', ');
    }

    private parseMobileNumber(text: string | undefined): number {
        const n = parseFloat(text ? text : '0');
        return Number.isFinite(n) ? n : 0;
    }

    private mobileGpa(value: string | number | undefined): number {
        const text = this.mobileValueToString(value).trim();
        const points = Number(text);
        return text && Number.isFinite(points) && points >= 0 ? points : -1;
    }

    private getMobileTermText(semester: MobileJwSemesterItem): string {
        const year = semester.year ? semester.year : '';
        const name = semester.name ? semester.name : '';
        if (year.length > 0 && name.length > 0) {
            return year + name;
        }
        if (semester.code && semester.code.length > 0) {
            return semester.code;
        }
        return semester.id ? semester.id : '';
    }

    private async getMobileSemesterData(session: MobileJwSession): Promise<MobileJwSemesterResponse | undefined> {
        if (session !== userData.mobileSession) {
            return undefined;
        }
        if (this.semesters && this.semesterExpires > Date.now()) {
            return this.semesters;
        }
        if (this.semesterTask) {
            return this.semesterTask;
        }
        const task = mobileJwClient.getSemesters(session);
        this.semesterTask = task;
        try {
            const semesters = await task;
            if (this.semesterTask !== task || session !== userData.mobileSession) {
                return undefined;
            }
            const current = semesters ? this.getMobileCurrentSemester(semesters) : undefined;
            if (current?.id) {
                this.semesters = semesters;
                this.semesterExpires = Date.now() + 5 * 60 * 1000;
                session.currentSemesterId = current.id;
            }
            return semesters;
        } finally {
            if (this.semesterTask === task) {
                this.semesterTask = undefined;
            }
        }
    }

    private mapMobileCourseUnits(items: MobileJwCourseUnitItem[] | undefined): LessonTimeItem[] {
        const result: LessonTimeItem[] = [];
        if (!Array.isArray(items)) {
            return result;
        }
        for (let i = 0; i < items.length; i++) {
            const item = items[i];
            if (!item || typeof item.start_time !== 'string' || typeof item.end_time !== 'string') {
                continue;
            }
            const start = item.start_time;
            const end = item.end_time;
            const name = item.name ? item.name : (i + 1).toString();
            if (start.trim().length === 0 || end.trim().length === 0) {
                continue;
            }
            result.push({
                index: (i + 1).toString(),
                subIndex: '',
                name: name,
                start: start,
                end: end
            });
        }
        return result;
    }

    private async getMobileLessonTimeTable(session: MobileJwSession, semesterId: string): Promise<LessonTimeItem[]> {
        const units = await mobileJwClient.getCourseUnits(session, semesterId);
        return this.mapMobileCourseUnits(units);
    }

    private mobileValueToString(value: string | number | undefined): string {
        if (value === undefined || value === null) {
            return '';
        }
        if (typeof value === 'number') {
            return value.toString();
        }
        return value;
    }

    private mapMobileFreeRoomBuildings(campuses: MobileJwRoomCampus[] | undefined): FreeRoomBuilding[] {
        const result: FreeRoomBuilding[] = [];
        if (!campuses) {
            return result;
        }
        for (let i = 0; i < campuses.length; i++) {
            const campus = campuses[i];
            const campusId = campus.id ? campus.id : '';
            const campusName = campus.name ? campus.name : '';
            const buildings = campus.buildings ? campus.buildings : [];
            for (let j = 0; j < buildings.length; j++) {
                const building = buildings[j];
                const id = building.id ? building.id : '';
                const name = building.name ? building.name : '';
                if (id.trim().length === 0 || name.trim().length === 0) {
                    continue;
                }
                result.push({
                    id: id,
                    code: building.code ? building.code : '',
                    name: name,
                    campusId: campusId,
                    campusName: campusName
                });
            }
        }
        return result;
    }

    isRoomFree(occupyUnits: string, startUnit: number, endUnit: number): boolean {
        const start = Math.min(startUnit, endUnit);
        const end = Math.max(startUnit, endUnit);
        if (!occupyUnits || !Number.isInteger(start) || !Number.isInteger(end) ||
            start < 1 || end > occupyUnits.length) {
            return false;
        }
        return /^0+$/.test(occupyUnits.slice(start - 1, end));
    }

    private mapMobileFreeRoom(room: MobileJwRoomOccupancyRoom): FreeRoomItem {
        const roomId = room.room_id ? room.room_id : (room.id ? room.id : '');
        const roomName = room.room_name ? room.room_name : (room.name ? room.name : '');
        return {
            id: roomId,
            name: roomName,
            buildingName: room.building_name ? room.building_name : '',
            campusName: room.campus_name ? room.campus_name : '',
            floor: this.mobileValueToString(room.floor),
            capacity: this.mobileValueToString(room.room_capacity ? room.room_capacity : room.capacity),
            roomType: room.room_type ? room.room_type : (room.type ? room.type : ''),
            roomCode: room.room_code ? room.room_code : (room.code ? room.code : ''),
            occupyUnits: typeof room.occupy_units === 'string' ? room.occupy_units : '',
            startUnit: 1,
            endUnit: room.occupy_units?.length || 0
        };
    }

    private mergeWeek(grouped: Map<string, LessonItem>, items: MobileJwCourseTableItem[],
        week: number, weekStart: string, weekEnd: string): void {
        for (const item of items) {
            const name = (item.course_name || '').trim();
            const date = item.date || weekStart;
            if (!name || date < weekStart || date > weekEnd || !this.parseMobileDate(date)) {
                continue;
            }
            // 移动教务节次从 1 起，课表和作息数组从 0 起。
            const startClass = Number(item.start_unit || 1) - 1;
            const endClass = item.end_unit ? Number(item.end_unit) - 1 : startClass;
            if (!Number.isInteger(startClass) || !Number.isInteger(endClass) || startClass < 0 || endClass < startClass) {
                continue;
            }
            const teacher = this.joinMobileNames(item.teachers);
            const classroom = this.joinMobileNames(item.rooms);
            const weekday = this.getMobileWeekday(date);
            const key = name + '|' + teacher + '|' + classroom + '|' + weekday + '|' + startClass + '|' + endClass;
            const existing = grouped.get(key);
            if (existing) {
                if (!existing.week.includes(week)) {
                    existing.week.push(week);
                }
            } else {
                grouped.set(key, {
                    name: name,
                    teacher: teacher,
                    classroom: classroom,
                    week: [week],
                    startClass: startClass,
                    endClass: endClass,
                    weekday: weekday,
                    ignore: false
                });
            }
        }
    }

    private async getLessonDataFromMobile(session: MobileJwSession, todayOnly: boolean = false): Promise<LessonData | undefined> {
        const semesters = await this.getMobileSemesterData(session);
        const current = semesters ? this.getMobileCurrentSemester(semesters) : undefined;
        if (!current?.id || !current.start_date || !current.end_date) {
            return undefined;
        }
        const start = this.parseMobileDate(current.start_date);
        const end = this.parseMobileDate(current.end_date);
        if (!start || !end || end < start) {
            return undefined;
        }
        const monday = this.addMobileDays(start, -((start.getDay() + 6) % 7));
        const grouped = new Map<string, LessonItem>();
        const today = this.formatMobileDate(new Date());
        const weeks: StudyWeek[] = [];
        let weekCount = 0;
        let cursor = monday;
        while (cursor <= end) {
            weekCount++;
            if (weekCount > 53) {
                return undefined;
            }
            const from = this.formatMobileDate(cursor < start ? start : cursor);
            const sunday = this.addMobileDays(cursor, 6);
            const to = this.formatMobileDate(sunday > end ? end : sunday);
            if (!todayOnly || (today >= from && today <= to)) {
                weeks.push({ week: weekCount, start: todayOnly ? today : from, end: todayOnly ? today : to });
            }
            cursor = this.addMobileDays(cursor, 7);
        }
        // 保留按周查询的接口约定，每批最多三周，缺一周也不能覆盖完整缓存。
        const timeTable = this.getMobileLessonTimeTable(session, current.id).catch(() => undefined);
        const batchSize = 3;
        for (let offset = 0; offset < weeks.length; offset += batchSize) {
            if (session !== userData.mobileSession) {
                return undefined;
            }
            const requests: Promise<MobileJwCourseTableItem[] | undefined>[] = [];
            for (const range of weeks.slice(offset, offset + batchSize)) {
                requests.push(mobileJwClient.getCourseTables(session, current.id, range.start, range.end));
            }
            const responses = await Promise.all(requests);
            for (let i = 0; i < responses.length; i++) {
                const items = responses[i];
                if (!items || !Array.isArray(items)) {
                    return undefined;
                }
                const range = weeks[offset + i];
                this.mergeWeek(grouped, items, range.week, range.start, range.end);
            }
        }
        const units = await timeTable;
        if (session !== userData.mobileSession || !units || units.length === 0) {
            return undefined;
        }
        return {
            timeTable: units,
            lessons: Array.from(grouped.values()),
            firstDay: monday.getTime(),
            weekCount: weekCount
        };
    }

    async getTodayLessons(): Promise<LessonData | undefined> {
        const session = await this.ensureMobileSession();
        return session ? this.getLessonDataFromMobile(session, true) : undefined;
    }

    private mapMobileGrades(data: MobileJwGradeResponse): ScoreGroup[] | undefined {
        const semesters = data.semester_lessons;
        if (!Array.isArray(semesters)) {
            return undefined;
        }
        const groups: ScoreGroup[] = [];
        for (let i = 0; i < semesters.length; i++) {
            const semester = semesters[i];
            const lessons = semester.lessons ? semester.lessons : [];
            const list: ScoreItem[] = [];
            for (let j = 0; j < lessons.length; j++) {
                const lesson: MobileJwGradeLesson = lessons[j];
                const subject = lesson.course_name ? lesson.course_name : '';
                if (subject.trim().length === 0) {
                    continue;
                }
                list.push({
                    id: lesson.id ? lesson.id : subject,
                    subject: subject,
                    term: semester.code ? semester.code : (semester.id ? semester.id : ''),
                    subjectType: '',
                    score: this.mobileValueToString(lesson.score_text),
                    gradePoint: this.mobileValueToString(lesson.course_gp),
                    examType: '',
                    lessonType: '',
                    ranking: [],
                    notes: String(lesson.passed) === 'false' ? '未通过' : '',
                    credit: this.parseMobileNumber(lesson.course_credit)
                });
            }
            groups.push({
                term: semester.code ? semester.code : (semester.id ? semester.id : ''),
                list: list
            });
        }
        return groups;
    }

    private createEmptyAcademicInfoResult(): AcademicInfo {
        return {
            credit: 0,
            totalCredit: 0,
            subject: 0,
            totalSubject: 0,
            remainingCredit: -1,
            remainingSubject: -1,
            completedModuleCount: 0,
            totalModuleCount: 0,
            progressPercent: -1,
            gpa: 0,
            gpaTotalRank: 0,
            gpaRank: 0,
            auditResult: '',
            auditTime: '',
            auditRemark: '',
            moduleItems: []
        };
    }

    private roundAcademicNumber(value: number): number {
        if (!Number.isFinite(value)) {
            return 0;
        }
        return parseFloat(value.toFixed(2));
    }

    private normalizeMobileCourseName(name: string): string {
        return (name || '')
            .trim()
            .toLowerCase()
            .replace(/[\s\u3000\(\)\uff08\uff09]/g, '');
    }

    private isMobileGradeLessonPassed(lesson: MobileJwGradeLesson | undefined): boolean {
        if (!lesson) {
            return false;
        }
        if (String(lesson.passed) === 'true') {
            return true;
        }
        if (String(lesson.passed) === 'false') {
            return false;
        }
        return this.isPassedText(this.mobileValueToString(lesson.score_text));
    }

    private chooseBetterMobileGrade(next: MobileJwGradeLesson, prev: MobileJwGradeLesson): boolean {
        const nextPass = this.isMobileGradeLessonPassed(next);
        const prevPass = this.isMobileGradeLessonPassed(prev);
        if (nextPass && !prevPass) {
            return true;
        }
        if (!nextPass && prevPass) {
            return false;
        }
        const nextValue = this.parseNumberFromText(this.mobileValueToString(next.score_text));
        const prevValue = this.parseNumberFromText(this.mobileValueToString(prev.score_text));
        if (nextValue !== undefined && prevValue !== undefined) {
            return nextValue > prevValue;
        }
        if (nextValue !== undefined && prevValue === undefined) {
            return true;
        }
        return false;
    }

    private buildMobileGradeLessonMap(data: MobileJwGradeResponse | undefined): Map<string, MobileJwGradeLesson> {
        const result = new Map<string, MobileJwGradeLesson>();
        if (!data) {
            return result;
        }
        const semesters = data.semester_lessons ? data.semester_lessons : [];
        for (let i = 0; i < semesters.length; i++) {
            const semester = semesters[i];
            const lessons = semester.lessons ? semester.lessons : [];
            for (let j = 0; j < lessons.length; j++) {
                const lesson = lessons[j];
                const subject = lesson.course_name ? lesson.course_name : '';
                const key = this.normalizeMobileCourseName(subject);
                if (key.length === 0) {
                    continue;
                }
                const prev = result.get(key);
                if (!prev || this.chooseBetterMobileGrade(lesson, prev)) {
                    result.set(key, lesson);
                }
            }
        }
        return result;
    }

    private createEmptyMobileAcademicPlanStats(): MobileAcademicPlanStats {
        return {
            totalCredit: 0,
            completedCredit: 0,
            totalSubject: 0,
            completedSubject: 0,
            courses: []
        };
    }

    private mergeMobileAcademicPlanStats(target: MobileAcademicPlanStats, source: MobileAcademicPlanStats): void {
        target.totalCredit += source.totalCredit;
        target.completedCredit += source.completedCredit;
        target.totalSubject += source.totalSubject;
        target.completedSubject += source.completedSubject;
        for (let i = 0; i < source.courses.length; i++) {
            target.courses.push(source.courses[i]);
        }
    }

    private getMobilePlanNumber(value: number | undefined): number {
        if (value === undefined) {
            return 0;
        }
        const parsed = Number(value);
        return Number.isFinite(parsed) ? parsed : 0;
    }

    private getMobilePlanGroupTitle(group: MobileJwCoursePlanGroup): string {
        const name = group.name ? (group.name + '').trim() : '';
        if (name.length > 0) {
            return name;
        }
        const courseTypeName = group.course_type_name ? (group.course_type_name + '').trim() : '';
        if (courseTypeName.length > 0) {
            return courseTypeName;
        }
        const id = group.id ? (group.id + '').trim() : '';
        if (id.length > 0) {
            return id;
        }
        return '\u672a\u547d\u540d\u6a21\u5757';
    }

    private createMobilePlanCourseDetail(course: MobileJwCoursePlanCourse, gradeMap: Map<string, MobileJwGradeLesson>, moduleTitle: string): AcademicCourseDetail | undefined {
        const subject = course.course_name ? (course.course_name + '').trim() : '';
        if (subject.length === 0) {
            return undefined;
        }
        const key = this.normalizeMobileCourseName(subject);
        const grade = gradeMap.get(key);
        const requiredCredit = this.getMobilePlanNumber(course.credits);
        const gradeCredit = grade ? this.parseMobileNumber(grade.course_credit) : 0;
        const passed = this.isMobileGradeLessonPassed(grade);
        let earnedCredit = 0;
        if (passed) {
            earnedCredit = requiredCredit > 0 ? requiredCredit : gradeCredit;
        }
        let identity = course.id ? (course.id + '').trim() : '';
        if (identity.length === 0 && course.course_code) {
            identity = (course.course_code + '').trim();
        }
        if (identity.length === 0) {
            identity = subject;
        }
        return {
            id: moduleTitle + '|' + identity + '|' + subject,
            courseCode: course.course_code ? (course.course_code + '').trim() : '',
            subject: subject,
            requiredCredit: this.roundAcademicNumber(requiredCredit),
            earnedCredit: this.roundAcademicNumber(earnedCredit),
            score: grade ? this.mobileValueToString(grade.score_text) : '',
            passText: passed ? '\u5df2\u901a\u8fc7' : '\u672a\u901a\u8fc7',
            passed: passed,
            notes: course.remark ? (course.remark + '').trim() : ''
        };
    }

    private buildMobilePlanDirectStats(group: MobileJwCoursePlanGroup, gradeMap: Map<string, MobileJwGradeLesson>, moduleTitle: string): MobileAcademicPlanStats {
        const stats = this.createEmptyMobileAcademicPlanStats();
        const courses = group.plan_courses ? group.plan_courses : [];
        for (let i = 0; i < courses.length; i++) {
            const detail = this.createMobilePlanCourseDetail(courses[i], gradeMap, moduleTitle);
            if (!detail) {
                continue;
            }
            stats.totalSubject += 1;
            stats.totalCredit += detail.requiredCredit;
            if (detail.passed) {
                stats.completedSubject += 1;
                stats.completedCredit += detail.earnedCredit > 0 ? detail.earnedCredit : detail.requiredCredit;
            }
            stats.courses.push(detail);
        }
        return stats;
    }

    private createMobilePlanModuleItem(title: string, parentTitle: string, isTopLevel: boolean, stats: MobileAcademicPlanStats): AcademicModuleItem {
        const totalCredit = this.roundAcademicNumber(stats.totalCredit);
        const completedCredit = this.roundAcademicNumber(Math.min(stats.completedCredit, stats.totalCredit));
        const remainingCredit = this.roundAcademicNumber(Math.max(totalCredit - completedCredit, 0));
        const remainingSubject = Math.max(stats.totalSubject - stats.completedSubject, 0);
        const courses: AcademicCourseDetail[] = [];
        for (let i = 0; i < stats.courses.length; i++) {
            const course = stats.courses[i];
            courses.push({
                id: course.id,
                courseCode: course.courseCode,
                subject: course.subject,
                requiredCredit: course.requiredCredit,
                earnedCredit: course.earnedCredit,
                score: course.score,
                passText: course.passText,
                passed: course.passed,
                notes: course.notes
            });
        }
        return {
            title: title,
            parentTitle: parentTitle,
            totalCredit: totalCredit,
            completedCredit: completedCredit,
            remainingCredit: remainingCredit,
            remainingSubject: remainingSubject,
            isTopLevel: isTopLevel,
            courses: courses
        };
    }

    private collectMobileCoursePlanGroup(group: MobileJwCoursePlanGroup, parentTitle: string, isTopLevel: boolean, gradeMap: Map<string, MobileJwGradeLesson>, moduleItems: AcademicModuleItem[]): MobileAcademicPlanStats {
        const title = this.getMobilePlanGroupTitle(group);
        const stats = this.buildMobilePlanDirectStats(group, gradeMap, title);
        const children = group.plan_course_groups ? group.plan_course_groups : [];
        for (let i = 0; i < children.length; i++) {
            const childStats = this.collectMobileCoursePlanGroup(children[i], title, false, gradeMap, moduleItems);
            this.mergeMobileAcademicPlanStats(stats, childStats);
        }
        const groupCredit = this.getMobilePlanNumber(group.credits);
        if (groupCredit > 0) {
            stats.totalCredit = groupCredit;
            if (stats.completedCredit > groupCredit) {
                stats.completedCredit = groupCredit;
            }
        }
        moduleItems.push(this.createMobilePlanModuleItem(title, parentTitle, isTopLevel, stats));
        return stats;
    }

    private mapMobileCoursePlan(plan: MobileJwCoursePlanResponse, grades: MobileJwGradeResponse | undefined): AcademicInfo | undefined {
        const groups = plan.plan_course_groups ? plan.plan_course_groups : [];
        if (groups.length === 0) {
            return undefined;
        }
        const gradeMap = this.buildMobileGradeLessonMap(grades);
        const moduleItems: AcademicModuleItem[] = [];
        const result = this.createEmptyAcademicInfoResult();
        for (let i = 0; i < groups.length; i++) {
            const stats = this.collectMobileCoursePlanGroup(groups[i], '', true, gradeMap, moduleItems);
            result.totalCredit += stats.totalCredit;
            result.credit += stats.completedCredit;
            result.totalSubject += stats.totalSubject;
            result.subject += stats.completedSubject;
            result.totalModuleCount += 1;
            if (Math.max(stats.totalCredit - stats.completedCredit, 0) <= 0 &&
                Math.max(stats.totalSubject - stats.completedSubject, 0) <= 0) {
                result.completedModuleCount += 1;
            }
        }
        result.totalCredit = this.roundAcademicNumber(result.totalCredit);
        result.credit = this.roundAcademicNumber(Math.min(result.credit, result.totalCredit));
        result.remainingCredit = this.roundAcademicNumber(Math.max(result.totalCredit - result.credit, 0));
        result.remainingSubject = Math.max(result.totalSubject - result.subject, 0);
        result.progressPercent = result.totalModuleCount > 0 ?
            Math.round(result.completedModuleCount * 100 / result.totalModuleCount) : -1;
        result.gpa = this.mobileGpa(grades?.total_gp);
        result.moduleItems = moduleItems;
        const hasAnyData = result.totalCredit > 0 || result.totalSubject > 0 || result.moduleItems.length > 0;
        return hasAnyData ? result : undefined;
    }

    private getAcademicInfoFromMobileGrades(grades: MobileJwGradeResponse): AcademicInfo | undefined {
        const gradeMap = this.buildMobileGradeLessonMap(grades);
        if (gradeMap.size === 0) {
            return undefined;
        }
        const result = this.createEmptyAcademicInfoResult();
        gradeMap.forEach((lesson: MobileJwGradeLesson) => {
            result.totalSubject += 1;
            const credit = this.parseMobileNumber(lesson.course_credit);
            if (credit > 0) {
                result.totalCredit += credit;
            }
            if (this.isMobileGradeLessonPassed(lesson)) {
                result.subject += 1;
                if (credit > 0) {
                    result.credit += credit;
                }
            }
        });
        result.totalCredit = this.roundAcademicNumber(result.totalCredit);
        result.credit = this.roundAcademicNumber(result.credit);
        result.gpa = this.mobileGpa(grades.total_gp);
        return result.totalSubject > 0 ? result : undefined;
    }

    private mapMobileExams(items: MobileJwExamTaskItem[]): ExamItem[] | undefined {
        if (items.length === 0) {
            return [];
        }
        const result: ExamItem[] = [];
        for (let i = 0; i < items.length; i++) {
            const item = items[i];
            const subject = item?.course_name;
            if (typeof subject !== 'string' || !subject.trim()) {
                continue;
            }
            const start = item.time_start ? item.time_start : '';
            const end = item.time_end ? item.time_end : '';
            const time = start.length > 0 && end.length > 0 ? start + '-' + end : start;
            result.push({
                subject: subject,
                date: item.date ? item.date : '',
                time: time,
                local: item.place_name ? item.place_name : '',
                type: item.exam_type_name ? item.exam_type_name : '',
                isOverdue: item.finished === true
            });
        }
        return result.length > 0 ? result : undefined;
    }

    private unwrapPossiblyJsonWrappedHtml(input: string): string {
        // preferences 閲屽彲鑳藉瓨浜嗭細
        // - 鐩存帴 HTML
        // - JSON锛堝惈 html/text/data 瀛楁锛?
        // - 鈥滃弻灞?JSON 瀛楃涓测€濓紙鍏?parse 鍑?string锛屽啀 parse 鍑?object锛?
        const s = (input || '').trim();
        if (!s)
            return '';
        const tryParse = (t: string): object | string | number | boolean | null | undefined => {
            try {
                return JSON.parse(t) as object | string | number | boolean | null;
            }
            catch (_) {
                return undefined;
            }
        };
        let p: object | string | number | boolean | null | undefined = tryParse(s);
        if (typeof p === 'string') {
            const inner = (p || '').trim();
            const p2 = tryParse(inner);
            if (p2 !== undefined)
                p = p2;
        }
        if (p && typeof p === 'object' && !Array.isArray(p)) {
            const obj = p as object;
            const html = this.getProp(obj, 'html');
            if (typeof html === 'string' && html.trim().length > 0)
                return html.trim();
            const text = this.getProp(obj, 'text');
            if (typeof text === 'string' && text.trim().length > 0)
                return text.trim();
            const data = this.getProp(obj, 'data');
            if (typeof data === 'string' && data.trim().length > 0)
                return data.trim();
        }
        return s;
    }
    private stripHtmlTags(html: string): string {
        return (html || '')
            .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, ' ')
            .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, ' ')
            .replace(/<[^>]+>/g, ' ')
            .replace(/&nbsp;/g, ' ')
            .replace(/&amp;/g, '&')
            .replace(/&lt;/g, '<')
            .replace(/&gt;/g, '>')
            .replace(/\s+/g, ' ')
            .trim();
    }
    private parseClassRangeFromText(text: string): number[] {
        // return [start, end]; empty => not found
        let m = text.match(/第\s*(\d+)\s*-\s*(\d+)\s*节/);
        if (m && m[1] && m[2])
            return [parseInt(m[1]), parseInt(m[2])];
        m = text.match(/第\s*(\d+)\s*节/);
        if (m && m[1]) {
            const v = parseInt(m[1]);
            return [v, v];
        }
        m = text.match(/(\d+)\s*-\s*(\d+)\s*节/);
        if (m && m[1] && m[2])
            return [parseInt(m[1]), parseInt(m[2])];
        return [];
    }
    private getCachedCourseTableHtml(): string {
        try {
            const v = preferencesUtil.getPreferencesValue('aust', 'courseTableHtml', '') as string;
            return (v || '').trim();
        }
        catch (_) {
            return '';
        }
    }
    private getCachedCourseTableHtmlRaw(): string {
        try {
            const v = preferencesUtil.getPreferencesValue('aust', 'courseTableHtmlRaw', '') as string;
            return (v || '').trim();
        }
        catch (_) {
            return '';
        }
    }
    private getCachedCourseTableHtmlMeta(): string {
        return preferencesUtil.getPreferencesValue('aust', 'courseTableHtmlMeta', '') as string;
    }

    private getCrawlerBase(): string {
        // 鐢辫缃〉鍐欏叆锛屽彲鐣欑┖锛涚湡鏈鸿闂數鑴戜笂鐨?Node 鏃惰濉啓鐢佃剳灞€鍩熺綉 IP锛堜緥濡?http://192.168.x.x:3000锛?
        const v = preferencesUtil.getPreferencesValue('aust', 'crawlerBase', '') as string;
        return (v || '').trim();
    }
    private extractEamsBaseFromUrl(url: string): string {
        const raw = (url || '').trim().replace(/&amp;/g, '&');
        if (!raw)
            return '';
        let s = raw;
        if (s.startsWith('//')) {
            s = 'https:' + s;
        }
        else if (s.startsWith('/')) {
            const origin = this.extractOriginFromUrl(AustEndpoints.BASE);
            if (!origin)
                return '';
            s = origin + s;
        }
        if (!(s.startsWith('http://') || s.startsWith('https://')))
            return '';
        let idx = s.indexOf('/eams/');
        if (idx >= 0)
            return s.substring(0, idx + 5);
        idx = s.indexOf('/eams?');
        if (idx >= 0)
            return s.substring(0, idx + 5);
        if (s.endsWith('/eams'))
            return s;
        return '';
    }
    private extractOriginFromUrl(url: string): string {
        const s = (url || '').trim();
        if (!s)
            return AustEndpoints.BASE;
        const m = s.match(/^https?:\/\/[^\/?#]+/i);
        if (m && m[0])
            return m[0];
        return AustEndpoints.BASE;
    }
    private extractOriginFromEamsBase(eamsBase: string): string {
        return this.extractOriginFromUrl(eamsBase);
    }
    private extractEamsPrefixFromBase(eamsBase: string): string {
        const e = (eamsBase || '').trim();
        if (!e)
            return this.extractOriginFromUrl(AustEndpoints.BASE);
        const idx = e.indexOf('/eams');
        if (idx > 0)
            return e.substring(0, idx);
        return this.extractOriginFromUrl(e);
    }
    private getStoredEamsBase(): string {
        try {
            const v = preferencesUtil.getPreferencesValue('aust', 'eamsBase', '') as string;
            const fromPref = this.extractEamsBaseFromUrl(v || '');
            if (fromPref.length > 0)
                return fromPref;
        }
        catch (_) {
        }
        const meta = this.getCachedCourseTableHtmlMeta();
        if (meta.length > 0) {
            const obj = this.safeJsonParse(meta);
            if (obj) {
                const candidates: string[] = [
                    this.pickFirstString(obj, ['fetchedUrl']),
                    this.pickFirstString(obj, ['preFetchedUrl']),
                    this.pickFirstString(obj, ['url']),
                    this.pickFirstString(obj, ['pageUrl'])
                ];
                for (let i = 0; i < candidates.length; i++) {
                    const base = this.extractEamsBaseFromUrl(candidates[i] || '');
                    if (base.length > 0) {
                        try {
                            preferencesUtil.putPreferencesValue('aust', 'eamsBase', base);
                        }
                        catch (_) {
                        }
                        return base;
                    }
                }
            }
        }
        const raw = this.getCachedCourseTableHtmlRaw();
        if (raw.length > 0) {
            const m = raw.match(/https?:\/\/[^"'\s<>]+\/eams(?:\/|\?|#)/i);
            if (m && m[0]) {
                const base = this.extractEamsBaseFromUrl(m[0]);
                if (base.length > 0)
                    return base;
            }
            const m2 = raw.match(/(\/http\/webvpn[0-9a-f]+\/eams)(?:\/|\?|#)/i);
            if (m2 && m2[1]) {
                const abs = this.extractOriginFromUrl(AustEndpoints.BASE) + m2[1];
                const base = this.extractEamsBaseFromUrl(abs);
                if (base.length > 0)
                    return base;
            }
        }
        return '';
    }
    private getCurrentEamsBase(): string {
        const stored = this.getStoredEamsBase();
        if (stored.length > 0)
            return stored;
        return AustEndpoints.EAMS;
    }
    private extractEamsBaseFromText(text: string, fallbackUrl: string = ''): string {
        const s = (text || '').replace(/&amp;/gi, '&');
        if (s.length > 0) {
            const absVpn = s.match(/https?:\/\/vpn\.aust\.edu\.cn\/http\/webvpn[0-9a-f]+\/eams(?:\/|\?|#)/i);
            if (absVpn && absVpn[0]) {
                const base = this.extractEamsBaseFromUrl(absVpn[0]);
                if (base.length > 0)
                    return base;
            }
            const relVpn = s.match(/\/http\/webvpn[0-9a-f]+\/eams(?:\/|\?|#)/i);
            if (relVpn && relVpn[0]) {
                const base = this.extractEamsBaseFromUrl(this.extractOriginFromUrl(AustEndpoints.BASE) + relVpn[0]);
                if (base.length > 0)
                    return base;
            }
            const direct = s.match(/https?:\/\/jwgl\.aust\.edu\.cn\/eams(?:\/|\?|#)/i);
            if (direct && direct[0]) {
                const base = this.extractEamsBaseFromUrl(direct[0]);
                if (base.length > 0)
                    return base;
            }
        }
        if (fallbackUrl.includes('/eams/') && /contextPath\s*:\s*["']\/eams["']/.test(s)) {
            const base = this.extractEamsBaseFromUrl(fallbackUrl);
            if (base.length > 0)
                return base;
        }
        return '';
    }
    private looksLikeEamsPage(html: string): boolean {
        const s = html || '';
        if (!s || s.length < 120)
            return false;
        return s.includes('contextPath:"/eams"') ||
            s.includes('contextPath : "/eams"') ||
            s.includes('App = {contextPath:"/eams"}') ||
            s.includes('/eams/static/') ||
            s.includes('studentInfoTb') ||
            s.includes('myPlanCompl.action') ||
            s.includes('stdDetail.action');
    }
    private async ensureEamsBase(): Promise<string> {
        const stored = this.getStoredEamsBase();
        if (stored.length > 0 && userData.cookies && userData.cookies.trim().length > 0) {
            try {
                const resp = await httpUtil.get(stored + '/home.action', {
                    header: {
                        'Cookie': userData.cookies,
                        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                        'Referer': AustEndpoints.BASE
                    }
                });
                const html = resp.result.toString();
                const discovered = this.extractEamsBaseFromText(html, stored + '/home.action');
                if (discovered.length > 0 && discovered !== stored) {
                    preferencesUtil.putPreferencesValue('aust', 'eamsBase', discovered);
                    austLogger.addLog('Network', 'ensureEamsBase refresh: ' + discovered);
                    return discovered;
                }
                if (this.looksLikeEamsPage(html))
                    return stored;
            }
            catch (_) {
            }
            preferencesUtil.delPreferencesValue('aust', 'eamsBase');
        }
        else if (stored.length > 0) {
            return stored;
        }
        if (!userData.cookies || userData.cookies.trim().length === 0)
            return '';
        const candidates: string[] = [
            AustEndpoints.BASE,
            AustEndpoints.WEBVPN_BASE + '/',
            AustEndpoints.WEBVPN_BASE + '/eams/home.action',
            AustEndpoints.DIRECT_BASE + '/eams/home.action',
            AustEndpoints.DIRECT_BASE + '/eams/stdBasicInfo.action'
        ];
        for (let i = 0; i < candidates.length; i++) {
            const url = candidates[i];
            try {
                const resp = await httpUtil.get(url, {
                    header: {
                        'Cookie': userData.cookies,
                        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                        'Referer': AustEndpoints.BASE
                    }
                });
                const html = resp.result.toString();
                const base = this.extractEamsBaseFromText(html, url);
                if (base.length > 0) {
                    preferencesUtil.putPreferencesValue('aust', 'eamsBase', base);
                    austLogger.addLog('Network', 'ensureEamsBase success: ' + base);
                    return base;
                }
            }
            catch (_) {
            }
        }
        austLogger.addLog('Network', 'ensureEamsBase failed: no usable base discovered');
        return '';
    }
    private getCurrentOrigin(): string {
        return this.extractOriginFromEamsBase(this.getCurrentEamsBase());
    }
    private getCurrentEamsPrefix(): string {
        return this.extractEamsPrefixFromBase(this.getCurrentEamsBase());
    }
    private needEnlinkVpn(): boolean {
        const base = this.getCurrentEamsBase();
        return /\/http\/webvpn[0-9a-f]+\/eams/i.test(base);
    }
    private withEnlinkVpn(url: string): string {
        const s = (url || '').trim();
        if (!s)
            return s;
        if (!this.needEnlinkVpn())
            return s;
        if (/(?:\?|&)(?:enlink-vpn|enlink_vpn)(?:=|&|$)/i.test(s))
            return s;
        return s + (s.includes('?') ? '&' : '?') + 'enlink-vpn';
    }
    private buildEamsUrl(pathOrUrl: string): string {
        const p = (pathOrUrl || '').trim();
        if (!p)
            return this.getCurrentEamsBase();
        if (p.startsWith('http://') || p.startsWith('https://'))
            return p;
        const eamsBase = this.getCurrentEamsBase().replace(/\/+$/, '');
        const eamsPrefix = this.getCurrentEamsPrefix().replace(/\/+$/, '');
        if (p === '/eams')
            return eamsPrefix + '/eams';
        if (p.startsWith('/eams/'))
            return eamsPrefix + p;
        if (p.startsWith('?'))
            return eamsBase + p;
        if (p.startsWith('/'))
            return eamsBase + p;
        return eamsBase + '/' + p;
    }
    private buildCourseTableUrl(pathOrUrl: string): string {
        return this.withEnlinkVpn(this.buildEamsUrl(pathOrUrl));
    }
    private decodeURIComponentSafe(text: string): string {
        try {
            return decodeURIComponent(text);
        }
        catch (_) {
            return text;
        }
    }
    private isIgnoredCourseParamKey(key: string): boolean {
        const k = (key || '').trim().toLowerCase();
        if (!k)
            return true;
        if (k === '_' || k === '__')
            return true;
        // 鏈嶅姟绔敊璇〉甯歌瀛楁锛屼笉鑳藉洖鏀惧埌璇捐〃鎺ュ彛
        if (k === 'stacktrace' || k === 'recorder')
            return true;
        if (k === 'exception' || k === 'message')
            return true;
        if (k === 'requesturi' || k === 'servletname')
            return true;
        if (k === 'enlink-vpn' || k === 'enlink_vpn')
            return true;
        if (k === 'vpn' || k === 'vpn_timestamp')
            return true;
        if (k === 'access_token' || k === 'accesstoken')
            return true;
        if (k.startsWith('vpn_') || k.startsWith('_vpn'))
            return true;
        if (k.includes('webvpn'))
            return true;
        return false;
    }
    private sanitizeCourseParams(params: Record<string, string>): Record<string, string> {
        const sanitized: Record<string, string> = {};
        const keys = Object.keys(params);
        for (let i = 0; i < keys.length; i++) {
            const rawKey = keys[i];
            const key = (rawKey || '').trim();
            if (!key)
                continue;
            if (this.isIgnoredCourseParamKey(key))
                continue;
            sanitized[key] = params[rawKey] || '';
        }
        return sanitized;
    }
    private sanitizeCourseQueryString(queryString: string): string {
        const q = (queryString || '').trim().replace(/^\?/, '');
        if (!q)
            return '';
        const parts = q.split('&');
        const pairs: string[] = [];
        for (let i = 0; i < parts.length; i++) {
            const seg = (parts[i] || '').trim();
            if (!seg)
                continue;
            const eq = seg.indexOf('=');
            const rawKey = (eq >= 0 ? seg.substring(0, eq) : seg).trim();
            if (!rawKey)
                continue;
            const key = this.decodeURIComponentSafe(rawKey).trim();
            if (!key || this.isIgnoredCourseParamKey(key))
                continue;
            const rawValue = eq >= 0 ? seg.substring(eq + 1) : '';
            const value = this.decodeURIComponentSafe(rawValue).trim();
            pairs.push(encodeURIComponent(key) + '=' + encodeURIComponent(value));
        }
        return pairs.join('&');
    }
    private extractIdsFromQueryString(queryString: string): string {
        const q = this.sanitizeCourseQueryString((queryString || '').trim().replace(/^\?/, ''));
        if (!q)
            return '';
        const m = q.match(/(?:^|&)ids=([^&]+)/i);
        if (!m || !m[1])
            return '';
        return this.decodeURIComponentSafe(m[1]).trim();
    }
    private extractSemesterIdFromQueryString(queryString: string): string {
        const q = this.sanitizeCourseQueryString((queryString || '').trim().replace(/^\?/, ''));
        if (!q)
            return '';
        const m = q.match(/(?:^|&)semester\.id=([^&]+)/i);
        if (!m || !m[1])
            return '';
        return this.decodeURIComponentSafe(m[1]).trim();
    }
    private isValidSemesterId(raw: string): boolean {
        const v = (raw || '').trim();
        return /^\d{1,8}$/.test(v);
    }
    private pickBestSemesterId(candidates: string[]): string {
        let bestLong = '';
        let bestAny = '';
        for (let i = 0; i < candidates.length; i++) {
            const v = (candidates[i] || '').trim();
            if (!this.isValidSemesterId(v))
                continue;
            if (!bestAny)
                bestAny = v;
            // EAMS 鐨?semester.id 甯歌 3 浣嶆暟锛堝 320锛夛紝浼樺厛閫夋嫨闀垮害>=3 鐨勫€欓€?
            if (v.length >= 3) {
                if (!bestLong || v.length > bestLong.length || (v.length === bestLong.length && v > bestLong)) {
                    bestLong = v;
                }
            }
        }
        return bestLong || bestAny;
    }
    private extractSemesterIdFromText(text: string): string {
        const s = (text || '')
            .replace(/&amp;/g, '&')
            .replace(/&#x3d;|&#61;/gi, '=');
        if (!s)
            return '';
        const candidates: string[] = [];
        const push = (raw: string): void => {
            const v = this.decodeURIComponentSafe((raw || '').trim());
            if (!this.isValidSemesterId(v))
                return;
            if (candidates.indexOf(v) < 0)
                candidates.push(v);
        };
        const q = this.extractCourseTableQueryFromHtml(s);
        const fromQ = this.extractSemesterIdFromQueryString(q);
        if (this.isValidSemesterId(fromQ))
            return fromQ;
        const inputRe: RegExp = /<input\b[^>]*>/gi;
        let im: RegExpExecArray | null;
        while ((im = inputRe.exec(s)) !== null) {
            const tag = im[0] || '';
            const name = this.extractAttr(tag, 'name').trim().toLowerCase();
            if (name !== 'semester.id')
                continue;
            push(this.extractAttr(tag, 'value'));
        }
        // semesterCalendar 鍒濆鍖栬剼鏈父鍚湁褰撳墠瀛︽湡 value:"320"
        const pluginRe: RegExp = /semesterCalendar\(\s*\{[\s\S]*?\bvalue\s*:\s*["'](\d{1,8})["'][\s\S]*?\}\s*,/gi;
        let pm: RegExpExecArray | null;
        while ((pm = pluginRe.exec(s)) !== null) {
            if (pm[1])
                push(pm[1]);
        }
        const getSemestersRe: RegExp = /getSemesters\([^)]*?\{[\s\S]*?\bvalue\s*:\s*["'](\d{1,8})["'][\s\S]*?\}/gi;
        let gm: RegExpExecArray | null;
        while ((gm = getSemestersRe.exec(s)) !== null) {
            if (gm[1])
                push(gm[1]);
        }
        // 瀛︽湡闈㈡澘閲屽父瑙?<table id="semesterCalendar_termTb"> ... <td val="300|320">...</td>
        const termBlock = s.match(/<table\b[^>]*id\s*=\s*["']semesterCalendar_termTb["'][^>]*>([\s\S]{0,4000}?)<\/table>/i);
        if (termBlock && termBlock[1]) {
            const valRe: RegExp = /\bval\s*=\s*["'](\d{1,8})["']/gi;
            let tm: RegExpExecArray | null;
            while ((tm = valRe.exec(termBlock[1])) !== null) {
                if (tm[1])
                    push(tm[1]);
            }
        }
        const patterns: RegExp[] = [
            /\bsemester\.id\s*[:=]\s*['"]?([^"'&\s<>{}]+)/i,
            /['"]semester\.id['"]\s*,\s*['"]([^'"]+)['"]/i,
            /\bsemester%2Eid%3[dD]([^&"'#<\s]+)/i
        ];
        for (let i = 0; i < patterns.length; i++) {
            const m = s.match(patterns[i]);
            if (!m || !m[1])
                continue;
            push(m[1]);
        }
        return this.pickBestSemesterId(candidates);
    }
    private getStoredCourseTableIds(): string {
        const isValidIds = (raw: string): boolean => {
            const v = (raw || '').trim();
            if (!v)
                return false;
            if (/^\d+$/.test(v))
                return v.length >= 4;
            return v.length >= 3;
        };
        try {
            const v = preferencesUtil.getPreferencesValue('aust', 'courseTableIds', '') as string;
            if (typeof v === 'string' && isValidIds(v))
                return v.trim();
        }
        catch (_) {
        }
        const meta = this.getCachedCourseTableHtmlMeta();
        if (meta.length > 0) {
            const metaObj = this.safeJsonParse(meta);
            if (metaObj) {
                const q = this.pickFirstString(metaObj, ['query', 'qs']);
                const fromQ = this.extractIdsFromQueryString(q);
                if (isValidIds(fromQ))
                    return fromQ;
                const fetched = this.pickFirstString(metaObj, ['fetchedUrl', 'preFetchedUrl', 'url']);
                const idx = fetched.indexOf('?');
                if (idx >= 0) {
                    const fromUrl = this.extractIdsFromQueryString(fetched.substring(idx + 1));
                    if (isValidIds(fromUrl))
                        return fromUrl;
                }
            }
        }
        const q1 = this.extractCourseTableQueryFromHtml(this.getCachedCourseTableHtml());
        const fromQ1 = this.extractIdsFromQueryString(q1);
        if (isValidIds(fromQ1))
            return fromQ1;
        const q2 = this.extractCourseTableQueryFromHtml(this.getCachedCourseTableHtmlRaw());
        const fromQ2 = this.extractIdsFromQueryString(q2);
        if (isValidIds(fromQ2))
            return fromQ2;
        return '';
    }
    private getStoredCourseTableSemesterId(): string {
        try {
            const v = preferencesUtil.getPreferencesValue('aust', 'courseTableSemesterId', '') as string;
            if (this.isValidSemesterId(v))
                return v.trim();
        }
        catch (_) {
        }
        const meta = this.getCachedCourseTableHtmlMeta();
        if (meta.length > 0) {
            const metaObj = this.safeJsonParse(meta);
            if (metaObj) {
                const q = this.pickFirstString(metaObj, ['query', 'qs']);
                const fromQ = this.extractSemesterIdFromQueryString(q);
                if (this.isValidSemesterId(fromQ))
                    return fromQ;
                const fetched = this.pickFirstString(metaObj, ['fetchedUrl', 'preFetchedUrl', 'url']);
                const idx = fetched.indexOf('?');
                if (idx >= 0) {
                    const fromUrl = this.extractSemesterIdFromQueryString(fetched.substring(idx + 1));
                    if (this.isValidSemesterId(fromUrl))
                        return fromUrl;
                }
            }
        }
        const fromCache = this.extractSemesterIdFromText(this.getCachedCourseTableHtml());
        if (this.isValidSemesterId(fromCache))
            return fromCache;
        const fromRaw = this.extractSemesterIdFromText(this.getCachedCourseTableHtmlRaw());
        if (this.isValidSemesterId(fromRaw))
            return fromRaw;
        return '';
    }
    private getCandidateIdsFromAccountPref(): string {
        try {
            const v = preferencesUtil.getPreferencesValue('aust', 'account', '') as string;
            const s = (v || '').trim();
            if (/^\d{3,}$/.test(s))
                return s;
            if (/^[0-9A-Za-z_-]{3,}$/.test(s))
                return s;
        }
        catch (_) {
        }
        return '';
    }
    private getCandidateIdsFromUserInfo(): string {
        const cands: string[] = [];
        if (userData.userInfo) {
            const id = (userData.userInfo.id || '').trim();
            const sid = (userData.userInfo.studentId || '').trim();
            if (id.length > 0)
                cands.push(id);
            if (sid.length > 0)
                cands.push(sid);
        }
        for (let i = 0; i < cands.length; i++) {
            const v = cands[i];
            if (/^\d{3,}$/.test(v))
                return v;
        }
        for (let i = 0; i < cands.length; i++) {
            const v = cands[i];
            if (/^[0-9A-Za-z_-]{3,}$/.test(v))
                return v;
        }
        const fromAccount = this.getCandidateIdsFromAccountPref();
        if (fromAccount.length > 0)
            return fromAccount;
        return '';
    }
    private async getCandidateIdsByRefreshingUserInfo(): Promise<string> {
        const existing = this.getCandidateIdsFromUserInfo();
        if (existing.length > 0)
            return existing;
        try {
            const info = await this.getUserInfo();
            if (info) {
                const id = (info.id || '').trim();
                const sid = (info.studentId || '').trim();
                if (/^\d{3,}$/.test(id))
                    return id;
                if (/^\d{3,}$/.test(sid))
                    return sid;
                if (/^[0-9A-Za-z_-]{3,}$/.test(id))
                    return id;
                if (/^[0-9A-Za-z_-]{3,}$/.test(sid))
                    return sid;
            }
        }
        catch (_) {
        }
        const fromAccount = this.getCandidateIdsFromAccountPref();
        if (fromAccount.length > 0)
            return fromAccount;
        return '';
    }
    private async getLessonDataViaCrawler(): Promise<LessonData | undefined> {
        const base = this.getCrawlerBase();
        if (!base)
            return undefined;
        try {
            const resp = await httpUtil.post(base.replace(/\/+$/, '') + '/api/eams/courseTableHtml', {
                header: {
                    'Content-Type': 'application/json; charset=utf-8'
                },
                extraData: JSON.stringify({ cookie: userData.cookies })
            });
            const text = resp.result.toString();
            const json = this.safeJsonParse(text);
            if (!json)
                return undefined;
            const html = this.getProp(json, 'html');
            if (typeof html !== 'string' || html.trim().length === 0)
                return undefined;
            return this.parseEamsCourseTable(html);
        }
        catch (e) {
            let errText = '';
            try {
                errText = JSON.stringify(e);
            }
            catch (_) {
                errText = '';
            }
            if (!errText || errText === '{}' || errText === 'null') {
                errText = String(e);
            }
            austLogger.addLog('Network', 'getLessonDataViaCrawler fail! ' + errText);
            return undefined;
        }
    }
    private safeJsonParse(text: string): object | undefined {
        try {
            const obj = JSON.parse(text) as object;
            if (obj && typeof obj === 'object' && !Array.isArray(obj))
                return obj;
            return undefined;
        }
        catch (_) {
            return undefined;
        }
    }
    private getProp(obj: object, key: string): object | string | number | boolean | null | undefined {
        // ArkTS 涓嶅厑璁?obj[key]锛岀敤 Reflect.get 鍏煎鍔ㄦ€佸瓧娈?
        try {
            return Reflect.get(obj, key) as object | string | number | boolean | null | undefined;
        }
        catch (_) {
            return undefined;
        }
    }
    private pickFirstString(obj: object, keys: string[]): string {
        for (let k of keys) {
            const v = this.getProp(obj, k);
            if (typeof v === 'string' && v.trim().length > 0)
                return v.trim();
            if (typeof v === 'number' && !Number.isNaN(v))
                return String(v);
        }
        return '';
    }
    private decodeHtmlEntities(text: string): string {
        return (text || '')
            .replace(/&nbsp;|&#160;/gi, ' ')
            .replace(/&amp;/gi, '&')
            .replace(/&lt;/gi, '<')
            .replace(/&gt;/gi, '>')
            .replace(/&quot;/gi, '"')
            .replace(/&#39;|&apos;/gi, '\'')
            .replace(/&#x([0-9a-f]+);?/gi, (_match: string, hex: string) => {
            const code = parseInt(hex, 16);
            return Number.isNaN(code) ? '' : String.fromCharCode(code);
        })
            .replace(/&#(\d+);?/g, (_match: string, dec: string) => {
            const code = parseInt(dec, 10);
            return Number.isNaN(code) ? '' : String.fromCharCode(code);
        });
    }
    private cleanHtmlText(html: string): string {
        return this.decodeHtmlEntities(this.stripHtmlTags(html || ''))
            .replace(/\s+/g, ' ')
            .trim();
    }
    private extractTableHtmlById(html: string, tableId: string): string {
        const matched = (html || '').match(new RegExp(`<table\\b[^>]*id\\s*=\\s*["']${tableId}["'][^>]*>([\\s\\S]*?)<\\/table>`, 'i'));
        if (!matched || !matched[1])
            return '';
        return matched[1];
    }
    private textIncludesAny(text: string, keywords: string[]): boolean {
        const raw = (text || '').trim();
        if (!raw)
            return false;
        const lower = raw.toLowerCase();
        for (let i = 0; i < keywords.length; i++) {
            const keyword = keywords[i];
            if (!keyword)
                continue;
            if (raw.includes(keyword) || lower.includes(keyword.toLowerCase()))
                return true;
        }
        return false;
    }
    private parseNumberFromText(raw: string): number | undefined {
        const matched = (raw || '').match(/-?\d+(?:\.\d+)?/);
        if (!matched || !matched[0])
            return undefined;
        const value = parseFloat(matched[0]);
        if (Number.isNaN(value))
            return undefined;
        return value;
    }
    private extractNumberList(text: string): number[] {
        const result: number[] = [];
        const re: RegExp = /-?\d+(?:\.\d+)?/g;
        let matched: RegExpExecArray | null;
        while ((matched = re.exec(text || '')) !== null) {
            const value = parseFloat(matched[0] || '');
            if (!Number.isNaN(value))
                result.push(value);
        }
        return result;
    }
    private isPassedText(raw: string): boolean {
        const text = (raw || '').trim();
        if (!text)
            return false;
        const value = this.parseNumberFromText(text);
        if (value !== undefined)
            return value >= 60;
        if (this.textIncludesAny(text, ['不及格', '不合格', '不通过', '未通过', 'fail', '否', '未完成'])) {
            return false;
        }
        if (this.textIncludesAny(text, ['及格', '合格', '通过', '优秀', '良好', '中等', 'pass', '是', '已完成', '完成'])) {
            return true;
        }
        return false;
    }
    private resolveProfileField(label: string): string {
        const normalized = (label || '')
            .replace(/[：:]/g, '')
            .replace(/\s+/g, '')
            .trim();
        if (!normalized)
            return '';
        if (this.textIncludesAny(normalized, ['姓名', '学生姓名']))
            return 'name';
        if (this.textIncludesAny(normalized, ['英文名', '英文姓名']))
            return 'englishName';
        if (this.textIncludesAny(normalized, ['性别']))
            return 'gender';
        if (this.textIncludesAny(normalized, ['学号']))
            return 'studentId';
        if (this.textIncludesAny(normalized, ['学院', '院系', '行政管理院系', '所属院系'])) {
            return 'college';
        }
        if (this.textIncludesAny(normalized, ['转专业', '专业申请']))
            return '';
        if (this.textIncludesAny(normalized, ['专业']))
            return 'major';
        if (this.textIncludesAny(normalized, ['年级']))
            return 'grade';
        if (this.textIncludesAny(normalized, ['班级', '所属班级']))
            return 'class';
        if (this.textIncludesAny(normalized, ['学制']))
            return 'schoolSystem';
        if (this.textIncludesAny(normalized, ['学历层次']))
            return 'educationLevel';
        if (this.textIncludesAny(normalized, ['学习形式']))
            return 'studyForm';
        if (this.textIncludesAny(normalized, ['学籍状态']))
            return 'studentStatus';
        if (this.textIncludesAny(normalized, ['是否在籍']))
            return 'isRegistered';
        if (this.textIncludesAny(normalized, ['是否在校']))
            return 'isOnCampus';
        if (this.textIncludesAny(normalized, ['所属校区', '校区']))
            return 'campus';
        if (this.textIncludesAny(normalized, ['入学时间', '入校时间']))
            return 'enrollmentDate';
        if (this.textIncludesAny(normalized, ['毕业时间']))
            return 'graduationDate';
        if (this.textIncludesAny(normalized, ['学籍生效日期']))
            return 'statusEffectiveDate';
        return '';
    }
    private assignProfileField(detail: UserProfileDetail, key: string, value: string): void {
        const text = (value || '').trim();
        if (!key || !text)
            return;
        switch (key) {
            case 'name':
                if (!detail.name)
                    detail.name = text;
                break;
            case 'englishName':
                if (!detail.englishName)
                    detail.englishName = text;
                break;
            case 'gender':
                if (!detail.gender)
                    detail.gender = text;
                break;
            case 'studentId':
                if (!detail.studentId)
                    detail.studentId = text;
                break;
            case 'college':
                if (!detail.college)
                    detail.college = text;
                break;
            case 'major':
                if (!detail.major)
                    detail.major = text;
                break;
            case 'grade':
                if (!detail.grade)
                    detail.grade = text;
                break;
            case 'class':
                if (!detail.class)
                    detail.class = text;
                break;
            case 'schoolSystem':
                if (!detail.schoolSystem)
                    detail.schoolSystem = text;
                break;
            case 'educationLevel':
                if (!detail.educationLevel)
                    detail.educationLevel = text;
                break;
            case 'studyForm':
                if (!detail.studyForm)
                    detail.studyForm = text;
                break;
            case 'studentStatus':
                if (!detail.studentStatus)
                    detail.studentStatus = text;
                break;
            case 'isRegistered':
                if (!detail.isRegistered)
                    detail.isRegistered = text;
                break;
            case 'isOnCampus':
                if (!detail.isOnCampus)
                    detail.isOnCampus = text;
                break;
            case 'campus':
                if (!detail.campus)
                    detail.campus = text;
                break;
            case 'enrollmentDate':
                if (!detail.enrollmentDate)
                    detail.enrollmentDate = text;
                break;
            case 'graduationDate':
                if (!detail.graduationDate)
                    detail.graduationDate = text;
                break;
            case 'statusEffectiveDate':
                if (!detail.statusEffectiveDate)
                    detail.statusEffectiveDate = text;
                break;
            default:
                break;
        }
    }
    private fillProfileSummary(detail: UserProfileDetail, summary: UserInfo): void {
        if (!detail.name)
            detail.name = summary.name || '';
        if (!detail.studentId)
            detail.studentId = summary.studentId || '';
        if (!detail.college)
            detail.college = summary.college || '';
        if (!detail.major)
            detail.major = summary.major || '';
        if (!detail.grade)
            detail.grade = summary.grade || '';
        if (!detail.class)
            detail.class = summary.class || '';
    }

    private resolveMobileProfileField(label: string): string {
        const normalized = (label || '').replace(/\s+/g, '').trim();
        if (!normalized)
            return '';
        if (normalized === '\u5b66\u53f7')
            return 'studentId';
        if (normalized === '\u4e2d\u6587\u59d3\u540d')
            return 'name';
        if (normalized === '\u82f1\u6587\u59d3\u540d')
            return 'englishName';
        if (normalized === '\u6027\u522b')
            return 'gender';
        if (normalized === '\u5e74\u7ea7')
            return 'grade';
        if (normalized === '\u5b66\u5236')
            return 'schoolSystem';
        if (normalized === '\u5b66\u5386\u5c42\u6b21')
            return 'educationLevel';
        if (normalized === '\u5b66\u4e60\u5f62\u5f0f')
            return 'studyForm';
        if (normalized === '\u7ba1\u7406\u90e8\u95e8' || normalized === '\u4e13\u4e1a\u9662\u7cfb')
            return 'college';
        if (normalized === '\u4e13\u4e1a')
            return 'major';
        if (normalized === '\u73ed\u7ea7')
            return 'class';
        if (normalized === '\u6821\u533a')
            return 'campus';
        if (normalized === '\u5165\u5b66\u65e5\u671f')
            return 'enrollmentDate';
        if (normalized === '\u9884\u6bd5\u4e1a\u65f6\u95f4')
            return 'graduationDate';
        if (normalized === '\u662f\u5426\u5728\u7c4d')
            return 'isRegistered';
        if (normalized === '\u662f\u5426\u5728\u6821')
            return 'isOnCampus';
        if (normalized === '\u662f\u5426\u6709\u5b66\u7c4d')
            return 'studentStatus';
        return '';
    }

    private applyMobileUserDetail(detail: UserProfileDetail, groups: MobileJwUserDetailGroup[]): void {
        for (let i = 0; i < groups.length; i++) {
            const group = groups[i];
            const items = group.content ? group.content : [];
            for (let j = 0; j < items.length; j++) {
                const item: MobileJwUserDetailItem = items[j];
                const title = item.title ? item.title : '';
                const content = item.content ? item.content : '';
                const key = this.resolveMobileProfileField(title);
                this.assignProfileField(detail, key, content);
            }
        }
    }

    private hasProfileDetailData(detail: UserProfileDetail): boolean {
        return !!(detail.name || detail.studentId || detail.college || detail.major ||
            detail.grade || detail.class || detail.enrollmentDate || detail.studentStatus);
    }

    private async getMobileProfileDetail(session: MobileJwSession): Promise<UserProfileDetail | undefined> {
        const detail = getEmptyUserProfileDetail();
        try {
            const groups = await mobileJwClient.getUserDetail(session);
            if (groups) {
                this.applyMobileUserDetail(detail, groups);
            }
        }
        catch (e) {
            austLogger.addLog('Network', 'mobile user detail failed');
        }
        if (!detail.gender) {
            detail.gender = session.gender;
        }
        this.fillProfileSummary(detail, mobileJwSessionToUserInfo(session));
        return this.hasProfileDetailData(detail) ? detail : undefined;
    }

    private mobileProfileToUserInfo(session: MobileJwSession, detail: UserProfileDetail | undefined): UserInfo {
        const info = mobileJwSessionToUserInfo(session);
        if (detail) {
            if (detail.name)
                info.name = detail.name;
            if (detail.studentId)
                info.studentId = detail.studentId;
            if (detail.college)
                info.college = detail.college;
            if (detail.major)
                info.major = detail.major;
            if (detail.grade)
                info.grade = detail.grade;
            if (detail.class)
                info.class = detail.class;
        }
        return info;
    }

    private hasUsefulUserInfo(info: UserInfo | undefined): boolean {
        if (!info)
            return false;
        return !!((info.name && info.name.trim().length > 0) ||
            (info.studentId && info.studentId.trim().length > 0) ||
            (info.college && info.college.trim().length > 0) ||
            (info.major && info.major.trim().length > 0) ||
            (info.grade && info.grade.trim().length > 0) ||
            (info.class && info.class.trim().length > 0));
    }
    private mergeUserInfo(target: UserInfo, source: UserInfo | undefined): void {
        if (!source)
            return;
        if (!target.id && source.id)
            target.id = source.id;
        if (!target.name && source.name)
            target.name = source.name;
        if (!target.studentId && source.studentId)
            target.studentId = source.studentId;
        if (!target.college && source.college)
            target.college = source.college;
        if (!target.major && source.major)
            target.major = source.major;
        if (!target.grade && source.grade)
            target.grade = source.grade;
        if (!target.class && source.class)
            target.class = source.class;
        const keys = Object.keys(source.xss);
        for (let i = 0; i < keys.length; i++) {
            const key = keys[i];
            if (!target.xss[key])
                target.xss[key] = source.xss[key];
        }
    }
    private logHttpSummary(tag: string, method: string, url: string, responseCode: number, body: string, note: string = ''): void {
        const parts: string[] = [
            method + ' ' + url.split('?')[0],
            `status=${responseCode}`,
            `len=${(body || '').length}`
        ];
        if (note)
            parts.push(note);
        austLogger.addLog(tag, parts.join(' | '));
    }
    private parseUserInfoFromHtml(rawHtml: string): UserInfo | undefined {
        const normalizedHtml = this.unwrapPossiblyJsonWrappedHtml(rawHtml);
        if (!normalizedHtml)
            return undefined;
        const userInfo = getEmptyUserInfo();
        const detail = getEmptyUserProfileDetail();
        const headerPatterns: RegExp[] = [
            /security\/my\.action[^>]*>\s*([^<()]{1,40})\(([0-9A-Za-z]{6,20})\)\s*<\/a>/i,
            />\s*([^<()]{1,40})\(([0-9A-Za-z]{6,20})\)\s*<\/a>/i
        ];
        for (let i = 0; i < headerPatterns.length; i++) {
            const matched = normalizedHtml.match(headerPatterns[i]);
            if (matched && matched[1] && matched[2]) {
                if (!userInfo.name)
                    userInfo.name = this.cleanHtmlText(matched[1]);
                if (!userInfo.studentId)
                    userInfo.studentId = this.cleanHtmlText(matched[2]);
                break;
            }
        }
        const tableHtml = this.extractTableHtmlById(normalizedHtml, 'studentInfoTb');
        const sourceHtml = tableHtml || normalizedHtml;
        const rowRe: RegExp = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
        let rowMatched: RegExpExecArray | null = rowRe.exec(sourceHtml);
        while (rowMatched !== null) {
            const rowHtml = rowMatched[1] || '';
            const cellRe: RegExp = /<t[dh]\b[^>]*>([\s\S]*?)<\/t[dh]>/gi;
            const cells: string[] = [];
            let cellMatched: RegExpExecArray | null = cellRe.exec(rowHtml);
            while (cellMatched !== null) {
                cells.push(cellMatched[1] || '');
                cellMatched = cellRe.exec(rowHtml);
            }
            if (cells.length >= 2) {
                for (let i = 0; i + 1 < cells.length; i += 2) {
                    const label = this.cleanHtmlText(cells[i]);
                    const value = this.cleanHtmlText(cells[i + 1]);
                    const key = this.resolveProfileField(label);
                    this.assignProfileField(detail, key, value);
                }
            }
            rowMatched = rowRe.exec(sourceHtml);
        }
        if (!userInfo.name && detail.name)
            userInfo.name = detail.name;
        if (!userInfo.studentId && detail.studentId)
            userInfo.studentId = detail.studentId;
        if (!userInfo.college && detail.college)
            userInfo.college = detail.college;
        if (!userInfo.major && detail.major)
            userInfo.major = detail.major;
        if (!userInfo.grade && detail.grade)
            userInfo.grade = detail.grade;
        if (!userInfo.class && detail.class)
            userInfo.class = detail.class;
        return this.hasUsefulUserInfo(userInfo) ? userInfo : undefined;
    }
    private getCellText(cells: AcademicPlanCell[], index: number): string {
        if (index < 0 || index >= cells.length)
            return '';
        return cells[index].text || '';
    }
    private formatAustTerm(term: string): string {
        if (!term)
            return term;
        let finalTerm = term.trim();
        finalTerm = finalTerm.replace(/(\d{4}-\d{4})\s*1$/, '$1第一学期');
        finalTerm = finalTerm.replace(/(\d{4}-\d{4})\s*2$/, '$1第二学期');
        finalTerm = finalTerm.replace(/(\d{4}-\d{4})\s*3$/, '$1第三学期');
        return finalTerm;
    }
    private buildScoreItemFromObject(row: object, index: number): ScoreItem {
        const subject = this.pickFirstString(row, ['kcmc', 'courseName', 'name']);
        const term = this.formatAustTerm(this.pickFirstString(row, ['xnxqmc', 'term', 'semester', 'xnxq']));
        const score = this.pickFirstString(row, ['zpzscj', 'score', 'cj']);
        const gradePoint = this.pickFirstString(row, ['course_gp', 'courseGp', 'gp', 'jd', 'xfjd', 'gradePoint', 'gpa']);
        const rankingLeft = parseInt(this.pickFirstString(row, ['pm', 'rank']), 10);
        const rankingRight = parseInt(this.pickFirstString(row, ['zrs', 'rankTotal']), 10);
        const credit = parseFloat(this.pickFirstString(row, ['xf', 'credit']));
        const idBase = this.pickFirstString(row, ['kcdm', 'courseCode', 'id']) || `${term}|${subject}|${index}`;
        return {
            id: `${idBase}|${index}`,
            subject: subject,
            term: term,
            subjectType: this.pickFirstString(row, ['kcxz', 'courseNature', 'subjectType']),
            score: score,
            gradePoint: gradePoint,
            examType: this.pickFirstString(row, ['bkcx', 'examType']),
            lessonType: this.pickFirstString(row, ['kclb', 'courseType', 'lessonType']),
            ranking: [
                Number.isNaN(rankingLeft) ? 0 : rankingLeft,
                Number.isNaN(rankingRight) ? 0 : rankingRight
            ],
            notes: this.pickFirstString(row, ['cjbzmc', 'notes', 'remark']),
            credit: Number.isNaN(credit) ? 0 : credit
        };
    }
    private groupScores(items: ScoreItem[]): ScoreGroup[] {
        const result: ScoreGroup[] = [];
        for (let i = 0; i < items.length; i++) {
            const item = items[i];
            const term = (item.term || '').trim();
            const index = result.findIndex((group: ScoreGroup) => group.term === term);
            if (index >= 0) {
                result[index].list.push(item);
            }
            else {
                result.push({
                    term: term,
                    list: [item]
                });
            }
        }
        return result;
    }
    private parseScoreGroupsFromJsonText(text: string): ScoreGroup[] | undefined {
        const json = this.safeJsonParse(text);
        if (!json)
            return undefined;
        const content = this.getProp(json, 'content');
        if (!content || typeof content !== 'object' || Array.isArray(content))
            return undefined;
        const listValue = this.getProp(content as object, 'list');
        if (!Array.isArray(listValue))
            return undefined;
        const items: ScoreItem[] = [];
        const list = listValue as object[];
        for (let i = 0; i < list.length; i++) {
            const row = list[i];
            if (!row || typeof row !== 'object' || Array.isArray(row))
                continue;
            const item = this.buildScoreItemFromObject(row, i);
            if (!item.subject || !item.score)
                continue;
            items.push(item);
        }
        return items.length > 0 ? this.groupScores(items) : undefined;
    }
    private parseScoreGroupsFromHtml(rawHtml: string): ScoreGroup[] | undefined {
        const html = this.unwrapPossiblyJsonWrappedHtml(rawHtml);
        if (!html)
            return undefined;
        const items: ScoreItem[] = [];
        let currentTerm = '';
        let rowIndex = 0;
        let subjectIndex = -1;
        let termIndex = -1;
        let scoreIndex = -1;
        let gradePointIndex = -1;
        let creditIndex = -1;
        let subjectTypeIndex = -1;
        let lessonTypeIndex = -1;
        let examTypeIndex = -1;
        let rankingIndex = -1;
        let notesIndex = -1;
        const rowRe: RegExp = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
        let rowMatched: RegExpExecArray | null;
        while ((rowMatched = rowRe.exec(html)) !== null) {
            const rowHtml = rowMatched[1] || '';
            const cellRe: RegExp = /<t[dh]\b([^>]*)>([\s\S]*?)<\/t[dh]>/gi;
            const cells: AcademicPlanCell[] = [];
            let cellMatched: RegExpExecArray | null;
            while ((cellMatched = cellRe.exec(rowHtml)) !== null) {
                cells.push({
                    attrs: cellMatched[1] || '',
                    html: cellMatched[2] || '',
                    text: this.cleanHtmlText(cellMatched[2] || '')
                });
            }
            if (cells.length === 0)
                continue;
            const rowText = cells.map((cell: AcademicPlanCell) => cell.text).join(' ').replace(/\s+/g, ' ').trim();
            const firstAttrs = (cells[0].attrs || '').toLowerCase();
            if ((cells.length === 1 || firstAttrs.includes('colspan')) &&
                (rowText.includes('学期') || rowText.includes('学年') || /20\d{2}/.test(rowText))) {
                currentTerm = this.formatAustTerm(rowText);
                continue;
            }
            const normalizedHeaders = cells.map((cell: AcademicPlanCell) => cell.text.replace(/[：:\s]/g, ''));
            const maybeSubjectIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['课程名称', '课程名', '科目名称']));
            let maybeScoreIndex = normalizedHeaders.findIndex((text: string) => text.includes('最终'));
            if (maybeScoreIndex < 0) {
                maybeScoreIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['总评', '成绩']) && !text.includes('补考'));
            }
            if (maybeSubjectIndex >= 0 && maybeScoreIndex >= 0) {
                subjectIndex = maybeSubjectIndex;
                scoreIndex = maybeScoreIndex;
                gradePointIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['GPA', 'gpa', '\u7ee9\u70b9', 'gradepoint']));
                termIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['学年学期', '开课学期', '学期']));
                creditIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['学分', '课程学分']));
                subjectTypeIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['课程性质', '课程属性']));
                lessonTypeIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['课程类别', '课程类型', '类别']));
                examTypeIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['考试性质', '考试方式', '考核方式']));
                rankingIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['排名']));
                notesIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['成绩标志', '备注', '说明']));
                continue;
            }
            if (subjectIndex < 0 || scoreIndex < 0)
                continue;
            const subject = this.getCellText(cells, subjectIndex);
            const score = this.getCellText(cells, scoreIndex);
            if (!subject || !score)
                continue;
            if (this.textIncludesAny(subject, ['课程名称', '课程名', '科目名称']))
                continue;
            const term = this.formatAustTerm(this.getCellText(cells, termIndex)) || currentTerm;
            const rankingText = this.getCellText(cells, rankingIndex);
            const rankingMatched = rankingText.match(/(\d+)\s*(?:\/|／)\s*(\d+)/);
            const credit = parseFloat(this.getCellText(cells, creditIndex));
            items.push({
                id: `${term}|${subject}|${rowIndex}`,
                subject: subject,
                term: term,
                subjectType: this.getCellText(cells, subjectTypeIndex),
                score: score,
                gradePoint: this.getCellText(cells, gradePointIndex),
                examType: this.getCellText(cells, examTypeIndex),
                lessonType: this.getCellText(cells, lessonTypeIndex),
                ranking: rankingMatched ? [parseInt(rankingMatched[1], 10), parseInt(rankingMatched[2], 10)] : [0, 0],
                notes: this.getCellText(cells, notesIndex),
                credit: Number.isNaN(credit) ? 0 : credit
            });
            rowIndex += 1;
        }
        return items.length > 0 ? this.groupScores(items) : undefined;
    }
    private parseAcademicPlanInfo(html: string): AcademicInfo | undefined {
        const normalizedHtml = this.unwrapPossiblyJsonWrappedHtml(html);
        if (!normalizedHtml)
            return undefined;
        const result: AcademicInfo = {
            credit: 0,
            totalCredit: 0,
            subject: 0,
            totalSubject: 0,
            remainingCredit: -1,
            remainingSubject: -1,
            completedModuleCount: 0,
            totalModuleCount: 0,
            progressPercent: -1,
            gpa: 0,
            gpaTotalRank: 0,
            gpaRank: 0,
            auditResult: '',
            auditTime: '',
            auditRemark: '',
            moduleItems: []
        };
        const summaryRows: AcademicPlanSummaryRow[] = [];
        const detailCourseMap = new Map<string, AcademicPlanDetailCourse>();
        let currentTopLevelTitle = '';
        let currentModuleRow: AcademicPlanSummaryRow | undefined = undefined;
        const rowRe: RegExp = /<tr\b([^>]*)>([\s\S]*?)<\/tr>/gi;
        let matched: RegExpExecArray | null;
        while ((matched = rowRe.exec(normalizedHtml)) !== null) {
            const body = matched[2] || '';
            const cells: AcademicPlanCell[] = [];
            const cellRe: RegExp = /<td\b([^>]*)>([\s\S]*?)<\/td>/gi;
            let cellMatched: RegExpExecArray | null;
            while ((cellMatched = cellRe.exec(body)) !== null) {
                const cellHtml = cellMatched[2] || '';
                const cell: AcademicPlanCell = {
                    attrs: cellMatched[1] || '',
                    html: cellHtml,
                    text: this.cleanHtmlText(cellHtml)
                };
                cells.push(cell);
            }
            if (cells.length === 0)
                continue;
            if (cells.length >= 2) {
                for (let i = 0; i + 1 < cells.length; i += 2) {
                    const label = cells[i].text.replace(/[：:\s]/g, '');
                    const value = cells[i + 1].text;
                    if (!label || !value)
                        continue;
                    if (this.textIncludesAny(label, ['要求学分/实修学分', '要求学分/已修学分', '已修学分/要求学分'])) {
                        const pair = this.extractNumberList(value);
                        if (pair.length >= 2) {
                            result.totalCredit = pair[0];
                            result.credit = pair[1];
                        }
                    }
                    else if (this.textIncludesAny(label, ['GPA', '绩点', '平均学分绩点'])) {
                        const gpa = this.parseNumberFromText(value);
                        if (gpa !== undefined)
                            result.gpa = gpa;
                    }
                    else if (this.textIncludesAny(label, ['审核结果'])) {
                        result.auditResult = value;
                    }
                    else if (this.textIncludesAny(label, ['审核时间'])) {
                        result.auditTime = value;
                    }
                    else if (this.textIncludesAny(label, ['备注'])) {
                        result.auditRemark = value;
                    }
                }
            }
            if (cells.length >= 5) {
                const firstAttrs = (cells[0].attrs || '').toLowerCase();
                if (firstAttrs.includes('colspan')) {
                    const title = cells[0].text.replace(/\s+/g, '');
                    const totalCredit = this.parseNumberFromText(cells[1].text);
                    const completedCredit = this.parseNumberFromText(cells[2].text);
                    if (totalCredit !== undefined && completedCredit !== undefined) {
                        const statusNumbers = this.extractNumberList(cells[4].html);
                        const remainingCredit = statusNumbers.length > 0 ? statusNumbers[0] : 0;
                        const remainingSubject = statusNumbers.length > 1 ? Math.floor(statusNumbers[1]) : 0;
                        const isTopLevel = !/^[（(]/.test(title);
                        if (isTopLevel) {
                            currentTopLevelTitle = title;
                        }
                        const summaryRow: AcademicPlanSummaryRow = {
                            title: title,
                            parentTitle: isTopLevel ? '' : currentTopLevelTitle,
                            totalCredit: totalCredit,
                            completedCredit: completedCredit,
                            remainingCredit: remainingCredit,
                            remainingSubject: remainingSubject,
                            isTopLevel: isTopLevel,
                            courses: []
                        };
                        summaryRows.push({
                            title: summaryRow.title,
                            parentTitle: summaryRow.parentTitle,
                            totalCredit: summaryRow.totalCredit,
                            completedCredit: summaryRow.completedCredit,
                            remainingCredit: summaryRow.remainingCredit,
                            remainingSubject: summaryRow.remainingSubject,
                            isTopLevel: summaryRow.isTopLevel,
                            courses: summaryRow.courses
                        });
                        currentModuleRow = summaryRow;
                        summaryRows[summaryRows.length - 1] = summaryRow;
                    }
                }
            }
            if (cells.length >= 7) {
                const rowNumber = cells[0].text;
                const courseCode = cells[1].text;
                const subjectName = cells[2].text;
                if (!subjectName || !courseCode)
                    continue;
                if (!/^\d+$/.test(rowNumber))
                    continue;
                if (this.textIncludesAny(subjectName, ['课程名称', '课程名']))
                    continue;
                const requiredCredit = this.parseNumberFromText(cells[3].text);
                const earnedCredit = this.parseNumberFromText(cells[4].text);
                const scoreText = cells[5].text;
                const passText = cells[6].text;
                const notes = cells.length > 7 ? cells[7].text : '';
                const key = `${courseCode}|${subjectName}`;
                if (!detailCourseMap.has(key)) {
                    const detailCourse: AcademicPlanDetailCourse = {
                        id: key,
                        courseCode: courseCode,
                        subject: subjectName,
                        requiredCredit: requiredCredit === undefined ? 0 : requiredCredit,
                        earnedCredit: earnedCredit === undefined ? 0 : earnedCredit,
                        scoreText: scoreText,
                        passText: passText,
                        notes: notes
                    };
                    detailCourseMap.set(key, detailCourse);
                }
                if (currentModuleRow) {
                    const moduleCourseId = `${currentModuleRow.title}|${courseCode}|${subjectName}`;
                    const existed = currentModuleRow.courses.some((course: AcademicCourseDetail) => course.id === moduleCourseId);
                    if (!existed) {
                        currentModuleRow.courses.push({
                            id: moduleCourseId,
                            courseCode: courseCode,
                            subject: subjectName,
                            requiredCredit: requiredCredit === undefined ? 0 : requiredCredit,
                            earnedCredit: earnedCredit === undefined ? 0 : earnedCredit,
                            score: scoreText,
                            passText: passText,
                            passed: this.textIncludesAny(passText, ['是', '通过', '合格', 'pass']) || this.isPassedText(scoreText),
                            notes: notes
                        });
                    }
                }
            }
        }
        const aggregateRows = summaryRows.filter((row: AcademicPlanSummaryRow) => row.isTopLevel);
        const rowsToUse = aggregateRows.length > 0 ? aggregateRows : summaryRows;
        if (rowsToUse.length > 0) {
            result.totalCredit = 0;
            result.credit = 0;
            result.remainingCredit = 0;
            result.remainingSubject = 0;
            for (let i = 0; i < rowsToUse.length; i++) {
                const row = rowsToUse[i];
                result.totalCredit += row.totalCredit;
                result.credit += row.completedCredit;
                result.remainingCredit += row.remainingCredit;
                result.remainingSubject += row.remainingSubject;
                if (row.remainingCredit <= 0 && row.remainingSubject <= 0) {
                    result.completedModuleCount += 1;
                }
            }
            result.totalModuleCount = rowsToUse.length;
            if (result.totalModuleCount > 0) {
                result.progressPercent = Math.round(result.completedModuleCount * 100 / result.totalModuleCount);
            }
        }
        if (detailCourseMap.size > 0) {
            let totalSubject = 0;
            let passedSubject = 0;
            let totalCredit = 0;
            let passedCredit = 0;
            detailCourseMap.forEach((course) => {
                totalSubject += 1;
                if (course.requiredCredit > 0)
                    totalCredit += course.requiredCredit;
                const passed = this.textIncludesAny(course.passText, ['是', '通过', '合格', 'pass']) ||
                    this.isPassedText(course.scoreText) ||
                    (course.requiredCredit > 0 && course.earnedCredit >= course.requiredCredit);
                if (passed) {
                    passedSubject += 1;
                    if (course.earnedCredit > 0) {
                        passedCredit += course.earnedCredit;
                    }
                    else if (course.requiredCredit > 0) {
                        passedCredit += course.requiredCredit;
                    }
                }
            });
            if (result.totalSubject <= 0)
                result.totalSubject = totalSubject;
            if (result.subject <= 0)
                result.subject = passedSubject;
            if (result.totalCredit <= 0)
                result.totalCredit = parseFloat(totalCredit.toFixed(2));
            if (result.credit <= 0)
                result.credit = parseFloat(passedCredit.toFixed(2));
        }
        const moduleItems: AcademicModuleItem[] = [];
        summaryRows.forEach((row: AcademicPlanSummaryRow) => {
            const courses: AcademicCourseDetail[] = [];
            row.courses.forEach((course: AcademicCourseDetail) => {
                const courseItem: AcademicCourseDetail = {
                    id: course.id,
                    courseCode: course.courseCode,
                    subject: course.subject,
                    requiredCredit: course.requiredCredit,
                    earnedCredit: course.earnedCredit,
                    score: course.score,
                    passText: course.passText,
                    passed: course.passed,
                    notes: course.notes
                };
                courses.push(courseItem);
            });
            const moduleItem: AcademicModuleItem = {
                title: row.title,
                parentTitle: row.parentTitle,
                totalCredit: row.totalCredit,
                completedCredit: row.completedCredit,
                remainingCredit: row.remainingCredit,
                remainingSubject: row.remainingSubject,
                isTopLevel: row.isTopLevel,
                courses: courses
            };
            moduleItems.push(moduleItem);
        });
        result.moduleItems = moduleItems;
        const hasAnyData = result.totalCredit > 0 || result.credit > 0 ||
            result.totalSubject > 0 || result.subject > 0 || result.remainingCredit >= 0 ||
            result.totalModuleCount > 0 || result.gpa > 0;
        return hasAnyData ? result : undefined;
    }
    private getDefaultTimeTable(): LessonTimeItem[] {
        const defaultStarts: string[] = [
            '08:00', '08:50', '09:55', '10:45',
            '14:00', '14:50', '15:55', '16:45',
            '19:00', '19:50', '20:40', '21:30'
        ];
        const defaultEnds: string[] = [
            '08:45', '09:35', '10:40', '11:30',
            '14:45', '15:35', '16:40', '17:30',
            '19:45', '20:35', '21:25', '22:15'
        ];
        const result: LessonTimeItem[] = [];
        for (let i = 1; i <= 12; i++) {
            let s = i <= defaultStarts.length ? defaultStarts[i - 1] : '00:00';
            let e = i <= defaultEnds.length ? defaultEnds[i - 1] : '00:00';
            result.push({ index: i.toString(), subIndex: '', name: i.toString(), start: s, end: e });
        }
        return result;
    }
    private getThisWeekMonday(): number {
        const now = new Date();
        const weekday = (now.getDay() + 6) % 7;
        const monday = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        monday.setDate(monday.getDate() - weekday);
        monday.setHours(0, 0, 0, 0);
        return monday.getTime();
    }
    private getStoredTermStart(): number {
        try {
            const v = cachedSchedule()?.firstDay;
            if (typeof v === 'number' && Number.isFinite(v) && v > 0)
                return v;
        }
        catch (_) {
        }
        return 0;
    }
    private mondayOfWeek(year: number, monthZeroBased: number, day: number): number {
        const d = new Date(year, monthZeroBased, day, 0, 0, 0, 0);
        const weekday = (d.getDay() + 6) % 7;
        if (weekday > 0)
            d.setDate(d.getDate() - weekday);
        return d.getTime();
    }
    private mondayOnOrAfter(year: number, monthZeroBased: number, day: number): number {
        const d = new Date(year, monthZeroBased, day, 0, 0, 0, 0);
        const weekday = (d.getDay() + 6) % 7;
        if (weekday > 0)
            d.setDate(d.getDate() + (7 - weekday));
        return d.getTime();
    }
    private extractAcademicYearFromHtml(html: string): string {
        const s = html || '';
        if (!s)
            return '';
        const selectedYearIndexMatch = s.match(/<input\b[^>]*\bid\s*=\s*["']semesterCalendar_year["'][^>]*\bindex\s*=\s*["']?(\d+)["']?[^>]*>/i);
        const selectedYearIndex = selectedYearIndexMatch && selectedYearIndexMatch[1]
            ? selectedYearIndexMatch[1].trim()
            : '';
        const yearMap = new Map<string, string>();
        const yearCellRe: RegExp = /<td\b[^>]*\bindex\s*=\s*["']?(\d+)["']?[^>]*>\s*(\d{4}\s*-\s*\d{4})\s*<\/td>/gi;
        let ym: RegExpExecArray | null;
        while ((ym = yearCellRe.exec(s)) !== null) {
            const idx = (ym[1] || '').trim();
            const yearText = (ym[2] || '').replace(/\s+/g, '');
            if (idx.length > 0 && /^\d{4}-\d{4}$/.test(yearText)) {
                yearMap.set(idx, yearText);
            }
        }
        if (selectedYearIndex.length > 0 && yearMap.has(selectedYearIndex)) {
            return yearMap.get(selectedYearIndex) || '';
        }
        // 鍏滃簳锛氬彇椤甸潰涓渶澶х殑瀛﹀勾锛屽 2025-2026
        const yearRe: RegExp = /(\d{4})\s*-\s*(\d{4})/g;
        let best = '';
        let bestEndYear = 0;
        let m: RegExpExecArray | null;
        while ((m = yearRe.exec(s)) !== null) {
            const y1 = parseInt(m[1] || '');
            const y2 = parseInt(m[2] || '');
            if (Number.isNaN(y1) || Number.isNaN(y2))
                continue;
            if (y2 > bestEndYear) {
                bestEndYear = y2;
                best = `${y1}-${y2}`;
            }
        }
        return best;
    }
    private inferSemesterNoFromSemesterId(semesterId: string): number {
        const s = (semesterId || '').trim();
        if (!s)
            return 0;
        const n = parseInt(s);
        if (Number.isNaN(n))
            return 0;
        // 甯歌锛?00=绗竴瀛︽湡锛?20=绗簩瀛︽湡
        if (s.endsWith('20') || n % 100 === 20)
            return 2;
        if (s.endsWith('00') || n % 100 === 0)
            return 1;
        // 鍏滃簳锛氭湯浣?1/2
        const tail = n % 10;
        if (tail === 1)
            return 1;
        if (tail === 2)
            return 2;
        return 0;
    }
    private estimateTermStartFromHtml(html: string): number {
        const s = html || '';
        if (!s)
            return 0;
        const params = this.extractHiddenParamsFromHtml(s);
        const semesterId = (params['semester.id'] || '').trim() ||
            this.extractSemesterIdFromText(s) ||
            this.getStoredCourseTableSemesterId();
        const semesterNo = this.inferSemesterNoFromSemesterId(semesterId);
        if (semesterNo !== 1 && semesterNo !== 2)
            return 0;
        let academicYear = this.extractAcademicYearFromHtml(s);
        if (!academicYear) {
            // 娌℃嬁鍒板骞存椂鎸夊綋鍓嶆椂闂村厹搴曪細
            // 2-8 鏈堟洿鍙兘鏄笂涓€瀛﹀勾涓嬪鏈燂紱9-1 鏈堟洿鍙兘鏄綋瀛﹀勾涓婂鏈熴€?
            const now = new Date();
            const y = now.getFullYear();
            const month = now.getMonth() + 1;
            if (semesterNo === 2) {
                if (month >= 2 && month <= 8)
                    academicYear = `${y - 1}-${y}`;
                else
                    academicYear = `${y}-${y + 1}`;
            }
            else {
                if (month >= 9)
                    academicYear = `${y}-${y + 1}`;
                else
                    academicYear = `${y - 1}-${y}`;
            }
        }
        const ym = academicYear.match(/(\d{4})-(\d{4})/);
        if (!ym || !ym[1] || !ym[2])
            return 0;
        const y1 = parseInt(ym[1]);
        const y2 = parseInt(ym[2]);
        if (Number.isNaN(y1) || Number.isNaN(y2))
            return 0;
        let candidate = 0;
        if (semesterNo === 1) {
            // 涓婂鏈燂細9 鏈堝紑瀛︼紝鍙?9/1 鎵€鍦ㄥ懆鐨勫懆涓€
            candidate = this.mondayOfWeek(y1, 8, 1);
        }
        else {
            // 涓嬪鏈燂細閫氬父鎸夆€?/24 涔嬪悗绗竴涓懆涓€鈥濅綔涓烘暀瀛︾涓€鍛ㄨ捣鐐癸紙閬垮厤鍋忔棭涓€鍛級
            candidate = this.mondayOnOrAfter(y2, 1, 24);
        }
        if (candidate <= 0)
            return 0;
        // 鍩烘湰鍚堢悊鎬ф鏌ワ細褰撳墠鍛ㄥ簲钀藉湪瀛︽湡鍛ㄥ尯闂村唴
        const now = Date.now();
        const currentWeek = Math.floor((now - candidate) / 604800000) + 1;
        if (currentWeek < 1 || currentWeek > 30)
            return 0;
        return candidate;
    }
    private getBestFirstDay(html: string): number {
        const estimated = this.estimateTermStartFromHtml(html);
        const stored = this.getStoredTermStart();
        const monday = this.getThisWeekMonday();
        const chosen = estimated > 0 ? estimated : (stored > 0 ? stored : monday);
        try {
            austLogger.addLog('Network', 'firstDay pick: estimated=' + estimated +
                ', stored=' + stored +
                ', monday=' + monday +
                ', chosen=' + chosen);
        }
        catch (_) {
        }
        return chosen;
    }
    private parseWeekRange(text: string): number[] {
        const cleaned = text.replace(/[^\d,-]/g, '');
        const parts = cleaned.split(',').filter(p => p.length > 0);
        const weeks: number[] = [];
        for (let p of parts) {
            if (p.includes('-')) {
                const r = p.split('-');
                const a = parseInt(r[0]);
                const b = parseInt(r[1]);
                if (!Number.isNaN(a) && !Number.isNaN(b)) {
                    for (let i = Math.min(a, b); i <= Math.max(a, b); i++)
                        weeks.push(i);
                }
            }
            else {
                const n = parseInt(p);
                if (!Number.isNaN(n))
                    weeks.push(n);
            }
        }
        return Array.from(new Set(weeks)).sort((a, b) => a - b);
    }
    private parseValidWeeksBits(bits: string): number[] {
        const s = (bits || '').trim();
        if (!s)
            return [];
        const weeks: number[] = [];
        // EAMS 甯歌 validWeeks 浣嶄覆绗?0 浣嶆槸鍗犱綅锛岀湡瀹炩€滅1鍛ㄢ€濅粠绱㈠紩 1 寮€濮嬨€?
        // 浣嗕篃鏈夌郴缁熺洿鎺ヤ粠绱㈠紩 0 琛ㄧず绗?鍛紝杩欓噷鍋氳嚜閫傚簲銆?
        const useZeroBasedWithPlaceholder = s.charAt(0) === '0';
        for (let i = 0; i < s.length; i++) {
            if (s.charAt(i) !== '1')
                continue;
            if (useZeroBasedWithPlaceholder) {
                if (i > 0)
                    weeks.push(i);
            }
            else {
                weeks.push(i + 1);
            }
        }
        return weeks;
    }
    private parseTaskActivityFromScript(html: string, unitCount: number): LessonItem[] {
        const lessons: LessonItem[] = [];
        let currentTeacher = '';
        let hasCurrentTask = false;
        let currentTaskName = '';
        let currentTaskTeacher = '';
        let currentTaskClassroom = '';
        let currentTaskWeeks: number[] = [];
        const tokenRe: RegExp = /(var\s+actTeachers\s*=\s*\[[\s\S]*?\]\s*;)|(?:\w+\s*=\s*)?new\s+TaskActivity\s*\(([\s\S]*?)\)\s*;|index\s*=\s*(\d+)\s*\*\s*unitCount\s*\+\s*(\d+)\s*;/g;
        let m: RegExpExecArray | null;
        while ((m = tokenRe.exec(html)) !== null) {
            if (m[1]) {
                const names: string[] = [];
                const nameRe: RegExp = /name\s*:\s*(?:"([^"]+)"|'([^']+)')/g;
                let nm: RegExpExecArray | null;
                while ((nm = nameRe.exec(m[1])) !== null) {
                    const n = (nm[1] || nm[2] || '').trim();
                    if (n.length > 0)
                        names.push(n);
                }
                currentTeacher = Array.from(new Set(names)).join(',');
                continue;
            }
            if (m[2]) {
                const args = m[2];
                const literals: string[] = [];
                const qRe: RegExp = /"([^"\\]*(?:\\.[^"\\]*)*)"|'([^'\\]*(?:\\.[^'\\]*)*)'/g;
                let qm: RegExpExecArray | null;
                while ((qm = qRe.exec(args)) !== null) {
                    const lit = (qm[1] || qm[2] || '')
                        .replace(/\\"/g, '"')
                        .replace(/\\'/g, "'")
                        .replace(/\\\\/g, '\\');
                    literals.push(lit);
                }
                // 鍏煎涓ょ被鍙傛暟锛氱洿鎺ュ瓧绗︿覆鍙傛暟銆佹垨 actTeacherId.join(',') 杩欑被鍙橀噺鍙傛暟銆?
                // 绋冲Ε鍋氭硶锛氬厛瀹氫綅鈥滃懆娆′綅涓测€?闀?01 涓?锛屽啀鎸夌浉瀵逛綅缃彇璇剧▼鍚?鏁欏銆?
                let weekBitsIndex = -1;
                for (let i = 0; i < literals.length; i++) {
                    if (/^[01]{8,}$/.test(literals[i] || '')) {
                        weekBitsIndex = i;
                        break;
                    }
                }
                if (weekBitsIndex >= 0) {
                    const rawName = weekBitsIndex >= 3 ? (literals[weekBitsIndex - 3] || '') :
                        (literals.length > 0 ? (literals[0] || '') : '');
                    const cleanedName = rawName.replace(/\([^()]*\)\s*$/, '').trim();
                    const classroom = (weekBitsIndex >= 1 ? (literals[weekBitsIndex - 1] || '') : '').trim();
                    const weeks = this.parseValidWeeksBits(literals[weekBitsIndex] || '');
                    currentTaskName = cleanedName.length > 0 ? cleanedName : rawName.trim();
                    currentTaskTeacher = currentTeacher;
                    currentTaskClassroom = classroom;
                    currentTaskWeeks = weeks;
                    hasCurrentTask = currentTaskName.length > 0 && currentTaskWeeks.length > 0;
                }
                else {
                    hasCurrentTask = false;
                    currentTaskName = '';
                    currentTaskTeacher = '';
                    currentTaskClassroom = '';
                    currentTaskWeeks = [];
                }
                continue;
            }
            if (m[3] && m[4] && hasCurrentTask) {
                const weekday = parseInt(m[3]);
                const classIndex = parseInt(m[4]);
                if (Number.isNaN(weekday) || Number.isNaN(classIndex))
                    continue;
                if (weekday < 0 || weekday > 6 || classIndex < 0 || classIndex >= unitCount)
                    continue;
                if (currentTaskWeeks.length === 0)
                    continue;
                lessons.push({
                    name: currentTaskName,
                    teacher: currentTaskTeacher,
                    classroom: currentTaskClassroom,
                    week: currentTaskWeeks,
                    startClass: classIndex,
                    endClass: classIndex,
                    weekday,
                    ignore: false
                });
            }
        }
        if (lessons.length <= 1)
            return lessons;
        lessons.sort((a, b) => {
            if (a.weekday !== b.weekday)
                return a.weekday - b.weekday;
            if (a.name !== b.name)
                return a.name < b.name ? -1 : 1;
            return a.startClass - b.startClass;
        });
        const merged: LessonItem[] = [];
        for (let i = 0; i < lessons.length; i++) {
            const cur = lessons[i];
            const last = merged.length > 0 ? merged[merged.length - 1] : undefined;
            if (!last) {
                merged.push(cur);
                continue;
            }
            const sameIdentity = last.weekday === cur.weekday &&
                last.name === cur.name &&
                last.teacher === cur.teacher &&
                last.classroom === cur.classroom &&
                JSON.stringify(last.week) === JSON.stringify(cur.week);
            if (sameIdentity && cur.startClass <= last.endClass + 1) {
                if (cur.endClass > last.endClass)
                    last.endClass = cur.endClass;
            }
            else {
                merged.push(cur);
            }
        }
        return merged;
    }
    private getResponseCode(resp: object): number {
        try {
            const v = Reflect.get(resp, 'responseCode') as string | number | undefined;
            if (typeof v === 'number')
                return v;
            if (typeof v === 'string') {
                const n = parseInt(v);
                if (!Number.isNaN(n))
                    return n;
            }
        }
        catch (_) {
        }
        return -1;
    }
    private extractCourseTableQueryFromHtml(html: string): string {
        const s = (html || '')
            .replace(/&amp;/g, '&')
            .replace(/&#x3d;|&#61;/gi, '=');
        if (!s)
            return '';
        const m1 = s.match(/_paramstring\s*=\s*'([^']+)'/i);
        if (m1 && m1[1])
            return this.sanitizeCourseQueryString(m1[1].trim());
        const m1b = s.match(/_paramstring\s*=\s*"([^"]+)"/i);
        if (m1b && m1b[1])
            return this.sanitizeCourseQueryString(m1b[1].trim());
        const m2 = s.match(/courseTableForStd!courseTable\.action\?([^"'#\s<]+)/i);
        if (m2 && m2[1])
            return this.sanitizeCourseQueryString(m2[1].trim());
        const ids = s.match(/\bids\s*=\s*([^"'&\s<>{}]+)/i);
        if (ids && ids[1])
            return this.sanitizeCourseQueryString('setting.kind=std&ids=' + ids[1] + '&ignoreHead=1');
        const ids2 = s.match(/\bids\s*[:=]\s*['"]?([^"'&\s<>{}]+)/i);
        if (ids2 && ids2[1])
            return this.sanitizeCourseQueryString('setting.kind=std&ids=' + ids2[1] + '&ignoreHead=1');
        return '';
    }
    private pickBestIds(idsCandidates: string[]): string {
        if (idsCandidates.length === 0)
            return '';
        let bestNumeric = '';
        let bestGeneric = '';
        for (let i = 0; i < idsCandidates.length; i++) {
            const v = (idsCandidates[i] || '').trim();
            if (!v)
                continue;
            if (!bestGeneric)
                bestGeneric = v;
            if (/^\d+$/.test(v)) {
                if (bestNumeric.length === 0 ||
                    v.length > bestNumeric.length ||
                    (v.length === bestNumeric.length && v > bestNumeric)) {
                    bestNumeric = v;
                }
            }
        }
        return bestNumeric || bestGeneric;
    }
    private extractIdsFromText(text: string): string {
        const s = (text || '')
            .replace(/&amp;/g, '&')
            .replace(/&#x3d;|&#61;/gi, '=');
        if (!s)
            return '';
        const idsCandidates: string[] = [];
        const pushCandidate = (raw: string): void => {
            const v = this.decodeURIComponentSafe((raw || '').trim());
            if (!v)
                return;
            if (idsCandidates.indexOf(v) < 0)
                idsCandidates.push(v);
        };
        const q = this.extractCourseTableQueryFromHtml(s);
        if (q) {
            const qm = q.match(/(?:^|&)ids=([^&]+)/i);
            if (qm && qm[1])
                pushCandidate(qm[1]);
        }
        const addInputRe: RegExp = /addInput\([^)]*['"]ids['"]\s*,\s*['"]([^'"]+)['"][^)]*\)/gi;
        let am: RegExpExecArray | null;
        while ((am = addInputRe.exec(s)) !== null) {
            if (am[1])
                pushCandidate(am[1]);
        }
        const patterns: RegExp[] = [
            /courseTableForStd!courseTable\.action\?[^"'#<\s]*\bids=([^"'&#<\s]+)/i,
            /\bids\s*[:=]\s*['"]?([^"'&\s<>{}]+)/i,
            /['"]ids['"]\s*,\s*['"]([^'"]+)['"]/i,
            /\bids%3[dD]([^&"'#<\s]+)/i
        ];
        for (let i = 0; i < patterns.length; i++) {
            const m = s.match(patterns[i]);
            if (m && m[1])
                pushCandidate(m[1]);
        }
        return this.pickBestIds(idsCandidates);
    }
    private async fetchAndParseCourseTableByQuery(queryString: string): Promise<LessonData | undefined> {
        const q = this.sanitizeCourseQueryString((queryString || '').replace(/^\/+/, '').trim());
        if (!q)
            return undefined;
        const qs = /(?:^|&)ignoreHead=1(?:&|$)/i.test(q)
            ? q
            : this.sanitizeCourseQueryString(q + '&ignoreHead=1');
        const url = this.buildCourseTableUrl('/courseTableForStd!courseTable.action?' + qs.replace(/^\?/, ''));
        try {
            const data = await httpUtil.get(url, {
                header: {
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                    'Referer': this.buildEamsUrl('/courseTableForStd.action'),
                    'Origin': this.getCurrentOrigin(),
                    'X-Requested-With': 'XMLHttpRequest',
                    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
                }
            });
            const html = data.result.toString();
            const parsed = this.parseEamsCourseTable(html);
            if (parsed)
                return parsed;
            austLogger.addLog('Network', 'fetchAndParseCourseTableByQuery parse fail, htmlLen=' + (html ? html.length : 0));
            return undefined;
        }
        catch (e) {
            austLogger.addLog('Network', 'fetchAndParseCourseTableByQuery fail! ' + String(e));
            return undefined;
        }
    }
    private extractHiddenParamsFromHtml(html: string): Record<string, string> {
        const params: Record<string, string> = {};
        const s = (html || '');
        if (!s)
            return params;
        const inputRe: RegExp = /<input\b[^>]*>/gi;
        let im: RegExpExecArray | null;
        while ((im = inputRe.exec(s)) !== null) {
            const tag = im[0] || '';
            const name = this.extractAttr(tag, 'name').trim();
            if (!name)
                continue;
            const type = (this.extractAttr(tag, 'type') || '').toLowerCase();
            if (type && type !== 'hidden' && type !== 'text')
                continue;
            const value = this.extractAttr(tag, 'value').trim();
            const existing = (params[name] || '').trim();
            // 閬垮厤鍚庣画绌哄€兼妸鍓嶉潰宸叉嬁鍒扮殑鏈夋晥鍊艰鐩栨帀锛坰emester.id 鍦ㄩ儴鍒嗛〉闈細鍑虹幇杩欎釜闂锛?
            if (existing.length > 0 && value.length === 0)
                continue;
            params[name] = value;
        }
        const selectRe: RegExp = /<select\b([^>]*)>([\s\S]*?)<\/select>/gi;
        let sm2: RegExpExecArray | null;
        while ((sm2 = selectRe.exec(s)) !== null) {
            const openTag = '<select ' + (sm2[1] || '') + '>';
            const body = sm2[2] || '';
            const name = this.extractAttr(openTag, 'name').trim();
            if (!name)
                continue;
            if (params[name] && params[name].trim().length > 0)
                continue;
            let val = '';
            const selectedWithValue = body.match(/<option\b[^>]*selected[^>]*value\s*=\s*['"]([^'"]*)['"][^>]*>/i);
            if (selectedWithValue && selectedWithValue[1])
                val = selectedWithValue[1].trim();
            if (!val) {
                const firstWithValue = body.match(/<option\b[^>]*value\s*=\s*['"]([^'"]*)['"][^>]*>/i);
                if (firstWithValue && firstWithValue[1])
                    val = firstWithValue[1].trim();
            }
            if (!val) {
                const selectedText = body.match(/<option\b[^>]*selected[^>]*>([^<]*)<\/option>/i);
                if (selectedText && selectedText[1])
                    val = selectedText[1].trim();
            }
            if (!val) {
                const firstText = body.match(/<option\b[^>]*>([^<]*)<\/option>/i);
                if (firstText && firstText[1])
                    val = firstText[1].trim();
            }
            if (val.length > 0)
                params[name] = val;
        }
        // 璇捐〃鍏抽敭鍙傛暟 ids 鍙兘鍦?select銆侀摼鎺ユ垨鑴氭湰涓紝琛ラ綈瀹?
        if (!params['ids']) {
            const idFromText = this.extractIdsFromText(s);
            if (idFromText.length > 0)
                params['ids'] = idFromText;
        }
        if (!params['ids']) {
            const sm = s.match(/<select\b[^>]*name\s*=\s*['"]ids['"][^>]*>([\s\S]*?)<\/select>/i);
            if (sm && sm[1]) {
                const body = sm[1];
                const selected = body.match(/<option\b[^>]*selected[^>]*value\s*=\s*['"]([^'"]+)['"][^>]*>/i);
                if (selected && selected[1]) {
                    params['ids'] = selected[1];
                }
                else {
                    const first = body.match(/<option\b[^>]*value\s*=\s*['"]([^'"]+)['"][^>]*>/i);
                    if (first && first[1])
                        params['ids'] = first[1];
                }
            }
        }
        if (!params['ids']) {
            const keys = Object.keys(params);
            let best = '';
            for (let i = 0; i < keys.length; i++) {
                const k = keys[i];
                const kl = k.toLowerCase();
                const v = (params[k] || '').trim();
                if (!/^\d+$/.test(v))
                    continue;
                if (kl === 'semester.id' || kl.includes('semester'))
                    continue;
                if (kl === 'project.id' || kl.includes('project'))
                    continue;
                if (kl === 'startweek' || kl === 'startweek[]')
                    continue;
                if (kl === 'setting.kind')
                    continue;
                if (v.length < 4)
                    continue;
                if (kl.includes('ids') || /(?:^|[._])id$/.test(kl)) {
                    if (v.length > best.length)
                        best = v;
                }
            }
            if (!best) {
                for (let i = 0; i < keys.length; i++) {
                    const k = keys[i];
                    const kl = k.toLowerCase();
                    const v = (params[k] || '').trim();
                    if (!/^\d+$/.test(v))
                        continue;
                    if (kl === 'semester.id' || kl.includes('semester'))
                        continue;
                    if (kl === 'project.id' || kl.includes('project'))
                        continue;
                    if (v.length >= 5 && v.length > best.length)
                        best = v;
                }
            }
            if (best)
                params['ids'] = best;
        }
        if (!params['ids']) {
            const storedIds = this.getStoredCourseTableIds();
            if (storedIds.length > 0)
                params['ids'] = storedIds;
        }
        if (!params['ids']) {
            const fromUserInfo = this.getCandidateIdsFromUserInfo();
            if (fromUserInfo.length > 0)
                params['ids'] = fromUserInfo;
        }
        if (!params['ids']) {
            const fromAccount = this.getCandidateIdsFromAccountPref();
            if (fromAccount.length > 0)
                params['ids'] = fromAccount;
        }
        const semesterNow = (params['semester.id'] || '').trim();
        if (!semesterNow) {
            const semFromText = this.extractSemesterIdFromText(s);
            if (this.isValidSemesterId(semFromText))
                params['semester.id'] = semFromText;
        }
        if (!((params['semester.id'] || '').trim())) {
            const semStored = this.getStoredCourseTableSemesterId();
            if (this.isValidSemesterId(semStored))
                params['semester.id'] = semStored;
        }
        const cleaned = this.sanitizeCourseParams(params);
        if (!cleaned['startWeek'])
            cleaned['startWeek'] = '';
        if (!cleaned['setting.kind'])
            cleaned['setting.kind'] = 'std';
        if (!cleaned['ignoreHead'])
            cleaned['ignoreHead'] = '1';
        if (!((cleaned['semester.id'] || '').trim())) {
            const semStored = this.getStoredCourseTableSemesterId();
            if (this.isValidSemesterId(semStored))
                cleaned['semester.id'] = semStored;
        }
        if (this.isValidSemesterId(cleaned['semester.id'] || '')) {
            try {
                preferencesUtil.putPreferencesValue('aust', 'courseTableSemesterId', (cleaned['semester.id'] || '').trim());
            }
            catch (_) {
            }
        }
        return cleaned;
    }
    private toFormBody(params: Record<string, string>): string {
        const safeParams = this.sanitizeCourseParams(params);
        const keys = Object.keys(safeParams);
        const pairs: string[] = [];
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const v = safeParams[k] || '';
            pairs.push(encodeURIComponent(k) + '=' + encodeURIComponent(v));
        }
        return pairs.join('&');
    }
    private mergeMissingParams(target: Record<string, string>, source: Record<string, string>): void {
        const keys = Object.keys(source);
        for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            const sv = (source[k] || '').trim();
            if (!sv)
                continue;
            const tv = (target[k] || '').trim();
            if (!tv)
                target[k] = sv;
        }
    }
    private async fetchReplayParamsFromServer(): Promise<Record<string, string>> {
        const empty: Record<string, string> = {};
        const headers: Record<string, string> = {
            'Cookie': userData.cookies,
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
            'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
            'Referer': this.buildEamsUrl('/courseTableForStd.action'),
            'Origin': this.getCurrentOrigin(),
            'X-Requested-With': 'XMLHttpRequest',
            'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
        };
        const baseSeed: Record<string, string> = {
            'ignoreHead': '1',
            'setting.kind': 'std',
            'startWeek': ''
        };
        const storedIds = this.getStoredCourseTableIds();
        if (storedIds.length > 0)
            baseSeed['ids'] = storedIds;
        const storedSemester = this.getStoredCourseTableSemesterId();
        if (this.isValidSemesterId(storedSemester))
            baseSeed['semester.id'] = storedSemester;
        const baseBody = this.toFormBody(baseSeed);
        const fillIdsFromText = (params: Record<string, string>, text: string): void => {
            const t = (text || '');
            const decoded = t
                .replace(/&amp;/g, '&')
                .replace(/&#x3d;|&#61;/gi, '=');
            if (!params['ids']) {
                const ids = this.extractIdsFromText(decoded);
                if (ids.length > 0)
                    params['ids'] = ids;
            }
        };
        const persistPicked = (picked: Record<string, string>): void => {
            try {
                preferencesUtil.putPreferencesValue('aust', 'courseTableIds', picked['ids'] || '');
                const sem = (picked['semester.id'] || '').trim();
                if (this.isValidSemesterId(sem)) {
                    preferencesUtil.putPreferencesValue('aust', 'courseTableSemesterId', sem);
                }
            }
            catch (_) {
            }
        };
        try {
            let bestWithIds: Record<string, string> | undefined;
            const handleAttemptHtml = (name: string, html: string): Record<string, string> | undefined => {
                const params = this.extractHiddenParamsFromHtml(html);
                fillIdsFromText(params, html);
                if (!params['startWeek'])
                    params['startWeek'] = '';
                if (!params['setting.kind'])
                    params['setting.kind'] = 'std';
                if (!params['ignoreHead'])
                    params['ignoreHead'] = '1';
                const semNow = (params['semester.id'] || '').trim();
                if (!this.isValidSemesterId(semNow)) {
                    const semFromText = this.extractSemesterIdFromText(html);
                    if (this.isValidSemesterId(semFromText))
                        params['semester.id'] = semFromText;
                }
                if (!params['ids']) {
                    const fromUserInfo = this.getCandidateIdsFromUserInfo();
                    if (fromUserInfo.length > 0) {
                        params['ids'] = fromUserInfo;
                        austLogger.addLog('Network', 'fetchReplayParamsFromServer ' + name + ' use userInfo');
                    }
                }
                austLogger.addLog('Network', 'fetchReplayParamsFromServer ' + name +
                    ' htmlLen=' + html.length +
                    ', keys=' + Object.keys(params).join(',') +
                    ', semester.id=' + (params['semester.id'] || ''));
                if (!params['ids'])
                    return undefined;
                const v = (params['ids'] || '').trim();
                const valid = (/^\d+$/.test(v) && v.length >= 4) || (!/^\d+$/.test(v) && v.length >= 3);
                if (!valid)
                    return undefined;
                if (!bestWithIds)
                    bestWithIds = params;
                if (this.isValidSemesterId(params['semester.id'] || '')) {
                    return params;
                }
                return undefined;
            };
            const tryGetAndHandle = async (name: string, url: string): Promise<Record<string, string> | undefined> => {
                try {
                    const r = await httpUtil.get(url, { header: headers });
                    const code = this.getResponseCode(r as object);
                    return handleAttemptHtml(name + '#' + code, r.result.toString());
                }
                catch (e) {
                    austLogger.addLog('Network', 'fetchReplayParamsFromServer ' + name + ' fail! ' + String(e));
                    return undefined;
                }
            };
            const tryPostAndHandle = async (name: string, url: string, body: string): Promise<Record<string, string> | undefined> => {
                try {
                    const r = await httpUtil.post(url, { header: headers, extraData: body });
                    const code = this.getResponseCode(r as object);
                    return handleAttemptHtml(name + '#' + code, r.result.toString());
                }
                catch (e) {
                    austLogger.addLog('Network', 'fetchReplayParamsFromServer ' + name + ' fail! ' + String(e));
                    return undefined;
                }
            };
            // 鍏抽敭浼樺寲锛氭寜椤哄簭灏濊瘯锛屽懡涓湁鏁?semester.id 鍚庣珛鍗宠繑鍥烇紝閬垮厤缁х画鏃犳剰涔?POST 瀵艰嚧 403
            const firstGet = await tryGetAndHandle('get-courseTableForStd', this.buildCourseTableUrl('/courseTableForStd.action'));
            if (firstGet) {
                persistPicked(firstGet);
                return firstGet;
            }
            const postStd = await tryPostAndHandle('post-courseTableForStd', this.buildCourseTableUrl('/courseTableForStd.action'), baseBody);
            if (postStd) {
                persistPicked(postStd);
                return postStd;
            }
            const postAction = await tryPostAndHandle('post-courseTableAction', this.buildCourseTableUrl('/courseTableForStd!courseTable.action?ignoreHead=1'), baseBody);
            if (postAction) {
                persistPicked(postAction);
                return postAction;
            }
            const getAction = await tryGetAndHandle('get-courseTableAction', this.buildCourseTableUrl('/courseTableForStd!courseTable.action?ignoreHead=1&setting.kind=std&startWeek='));
            if (getAction) {
                persistPicked(getAction);
                return getAction;
            }
            const picked = bestWithIds;
            if (picked) {
                if (!this.isValidSemesterId(picked['semester.id'] || '')) {
                    const semStored = this.getStoredCourseTableSemesterId();
                    if (this.isValidSemesterId(semStored))
                        picked['semester.id'] = semStored;
                }
                persistPicked(picked);
                return picked;
            }
            return empty;
        }
        catch (e) {
            austLogger.addLog('Network', 'fetchReplayParamsFromServer fail! ' + String(e));
            return empty;
        }
    }
    private async fetchLessonDataByReplayingCourseTableForm(html: string): Promise<LessonData | undefined> {
        const params = this.extractHiddenParamsFromHtml(html);
        const needRefreshFromServer = !params['ids'] ||
            !params['semester.id'] ||
            !!params['stackTrace'] ||
            !!params['recorder'];
        if (needRefreshFromServer) {
            const serverParams = await this.fetchReplayParamsFromServer();
            this.mergeMissingParams(params, serverParams);
            austLogger.addLog('Network', 'replayCourseTableForm mergeFromServer: keys=' + Object.keys(serverParams).join(',') +
                ', semester.id=' + (serverParams['semester.id'] || '') +
                ', needRefresh=' + (needRefreshFromServer ? '1' : '0'));
        }
        if (!params['startWeek'])
            params['startWeek'] = '';
        if (!params['setting.kind'])
            params['setting.kind'] = 'std';
        if (!params['ignoreHead'])
            params['ignoreHead'] = '1';
        if (!((params['semester.id'] || '').trim())) {
            const semFromHtml = this.extractSemesterIdFromText(html);
            if (this.isValidSemesterId(semFromHtml))
                params['semester.id'] = semFromHtml;
        }
        if (!((params['semester.id'] || '').trim())) {
            const semStored = this.getStoredCourseTableSemesterId();
            if (this.isValidSemesterId(semStored))
                params['semester.id'] = semStored;
        }
        if (!params['ids']) {
            const fromUserInfo = await this.getCandidateIdsByRefreshingUserInfo();
            if (fromUserInfo.length > 0) {
                params['ids'] = fromUserInfo;
                austLogger.addLog('Network', 'replayCourseTableForm use userInfo');
            }
        }
        const body = this.toFormBody(params);
        if (!body || body.length === 0)
            return undefined;
        const headers: Record<string, string> = {
            'Cookie': userData.cookies,
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
            'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
            'Referer': this.buildEamsUrl('/courseTableForStd.action'),
            'Origin': this.getCurrentOrigin(),
            'X-Requested-With': 'XMLHttpRequest',
            'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
        };
        // 鏌愪簺閮ㄧ讲涓?POST 浼氱洿鎺ヨ繑鍥為敊璇〉锛屼絾 GET + query 鍙敤锛涘厛灏濊瘯涓€娆℃樉寮?query 鍥炴斁
        try {
            const qParams: Record<string, string> = {
                'ignoreHead': params['ignoreHead'] || '1',
                'setting.kind': params['setting.kind'] || 'std',
                'startWeek': params['startWeek'] || ''
            };
            if (params['semester.id'])
                qParams['semester.id'] = params['semester.id'];
            if (params['ids'])
                qParams['ids'] = params['ids'];
            if (qParams['ids']) {
                const query = this.toFormBody(qParams);
                const byQuery = await this.fetchAndParseCourseTableByQuery(query);
                if (byQuery)
                    return byQuery;
            }
        }
        catch (_) {
        }
        // 鍏堟寜琛ㄥ崟璇箟鍙戝埌 /courseTableForStd.action
        try {
            const r1 = await httpUtil.post(this.buildCourseTableUrl('/courseTableForStd.action'), {
                header: headers,
                extraData: body
            });
            const h1 = r1.result.toString();
            const p1 = this.parseEamsCourseTable(h1);
            if (p1)
                return p1;
            const q1 = this.extractCourseTableQueryFromHtml(h1);
            if (q1.length > 0) {
                const pq1 = await this.fetchAndParseCourseTableByQuery(q1);
                if (pq1)
                    return pq1;
            }
            const t1 = await this.fetchLessonDataFromTaskLinks(h1);
            if (t1)
                return t1;
        }
        catch (_) {
        }
        // 鍐嶇洿鎺ュ彂鍒版渶缁?action锛堟湁浜涘鏍″繀椤昏繖涓帴鍙ｏ級
        try {
            const r2 = await httpUtil.post(this.buildCourseTableUrl('/courseTableForStd!courseTable.action?ignoreHead=1'), {
                header: headers,
                extraData: body
            });
            const h2 = r2.result.toString();
            const p2 = this.parseEamsCourseTable(h2);
            if (p2)
                return p2;
            const q2 = this.extractCourseTableQueryFromHtml(h2);
            if (q2.length > 0) {
                const pq2 = await this.fetchAndParseCourseTableByQuery(q2);
                if (pq2)
                    return pq2;
            }
            const t2 = await this.fetchLessonDataFromTaskLinks(h2);
            if (t2)
                return t2;
        }
        catch (_) {
        }
        return undefined;
    }
    private extractTaskTableLinks(html: string): string[] {
        const s = (html || '')
            .replace(/&amp;/gi, '&')
            .replace(/&#x3d;|&#61;/gi, '=');
        if (!s)
            return [];
        const links: string[] = [];
        const absRe: RegExp = /https?:\/\/[^"'\s<>]+\/eams\/courseTableForStd!taskTable\.action\?[^"'\s<>]*lesson\.id=\d+[^"'\s<>]*/gi;
        let am: RegExpExecArray | null;
        while ((am = absRe.exec(s)) !== null) {
            const raw = (am[0] || '').trim();
            if (raw)
                links.push(raw);
        }
        const vpnRelRe: RegExp = /\/http\/webvpn[0-9a-f]+\/eams\/courseTableForStd!taskTable\.action\?[^"'\s<>]*lesson\.id=\d+[^"'\s<>]*/gi;
        let vm: RegExpExecArray | null;
        while ((vm = vpnRelRe.exec(s)) !== null) {
            const raw = (vm[0] || '').trim();
            if (raw)
                links.push(raw);
        }
        const relRe: RegExp = /\/eams\/courseTableForStd!taskTable\.action\?[^"'\s<>]*lesson\.id=\d+[^"'\s<>]*/gi;
        let m: RegExpExecArray | null;
        while ((m = relRe.exec(s)) !== null) {
            const raw = (m[0] || '').trim();
            if (raw)
                links.push(raw);
        }
        return Array.from(new Set(links));
    }
    private mergeLessons(items: LessonItem[]): LessonItem[] {
        if (items.length <= 1)
            return items;
        const map = new Map<string, LessonItem>();
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            const key = it.name + '|' + it.teacher + '|' + it.classroom + '|' +
                it.weekday + '|' + it.startClass + '|' + it.endClass + '|' + JSON.stringify(it.week);
            if (!map.has(key))
                map.set(key, it);
        }
        const arr = Array.from(map.values());
        arr.sort((a, b) => {
            if (a.weekday !== b.weekday)
                return a.weekday - b.weekday;
            if (a.startClass !== b.startClass)
                return a.startClass - b.startClass;
            return a.name < b.name ? -1 : (a.name > b.name ? 1 : 0);
        });
        return arr;
    }
    private async fetchLessonDataFromTaskLinks(html: string): Promise<LessonData | undefined> {
        const links = this.extractTaskTableLinks(html);
        if (links.length === 0)
            return undefined;
        const lessons: LessonItem[] = [];
        let hit = 0;
        const maxLinks = Math.min(links.length, 40);
        for (let i = 0; i < maxLinks; i++) {
            const href = links[i];
            let url = href;
            if (!(href.startsWith('http://') || href.startsWith('https://'))) {
                if (href.startsWith('/http/')) {
                    url = this.getCurrentOrigin() + href;
                }
                else if (href.startsWith('/eams/')) {
                    url = this.getCurrentEamsPrefix() + href;
                }
                else if (href.startsWith('/')) {
                    url = this.getCurrentOrigin() + href;
                }
                else {
                    url = this.buildEamsUrl('/' + href);
                }
            }
            try {
                const data = await httpUtil.get(url, {
                    header: {
                        'Cookie': userData.cookies,
                        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0'
                    }
                });
                const detailHtml = data.result.toString();
                // taskTable 椤甸潰閫氬父甯?TaskActivity 鑴氭湰锛岀洿鎺ヨ蛋鑴氭湰瑙ｆ瀽鏇寸ǔ
                const fromScript = this.parseTaskActivityFromScript(detailHtml, 12);
                if (fromScript.length > 0) {
                    hit++;
                    lessons.push(...fromScript);
                    continue;
                }
                const parsed = this.parseEamsCourseTable(detailHtml);
                if (parsed && parsed.lessons.length > 0) {
                    hit++;
                    lessons.push(...parsed.lessons);
                }
            }
            catch (_) {
            }
        }
        const merged = this.mergeLessons(lessons);
        try {
            austLogger.addLog('Network', 'fetchLessonDataFromTaskLinks links=' + links.length + ', hit=' + hit + ', lessons=' + merged.length);
        }
        catch (_) {
        }
        if (merged.length === 0)
            return undefined;
        return {
            lessons: merged,
            timeTable: this.getDefaultTimeTable(),
            firstDay: this.getBestFirstDay(html)
        };
    }
    private extractAttr(tag: string, attr: string): string {
        // 鍏煎 attr="..."銆乤ttr='...' 涓?attr=unquoted
        const escaped = (attr || '').replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        const re = new RegExp('\\b' + escaped + `\\s*=\\s*(?:"([^"]*)"|'([^']*)'|([^\\s>"']+))`, 'i');
        const m = tag.match(re);
        if (!m)
            return '';
        if (m[1])
            return m[1];
        if (m[2])
            return m[2];
        if (m[3])
            return m[3];
        return '';
    }
    private parseWeekdayFromText(text: string): number {
        const m = text.match(/(?:周|星期)?([一二三四五六日天])/);
        if (!m || !m[1])
            return -1;
        const c = m[1];
        const map: Record<string, number> = { '一': 0, '二': 1, '三': 2, '四': 3, '五': 4, '六': 5, '日': 6, '天': 6 };
        return map[c] ?? -1;
    }
    private parseEamsCourseTable(html: string): LessonData | undefined {
        // 鍏稿瀷 EAMS 璇捐〃锛歵d.infoTitle + title + id="TD{row}_{col}" + rowspan
        // class 鍙兘鏄?'infoTitle' / "infoTitle" / 鍚涓?class
        const tdRe: RegExp = /<td\b[^>]*\bclass\s*=\s*(?:"[^"]*\binfoTitle\b[^"]*"|'[^']*\binfoTitle\b[^']*')[^>]*>/gi;
        const lessons: LessonItem[] = [];
        let m: RegExpExecArray | null;
        // AUST 璇捐〃椤电殑 td id 褰㈠锛歍D{index}_{tableIndex}锛屽叾涓?index = weekday*unitCount + unitIndex
        // 鑰屼笉鏄父瑙佺殑 TD{row}_{col}锛坮ow/col锛夈€?
        const austUnitCountGuess = (() => {
            // 璇ラ〉闈㈣剼鏈噷甯歌锛歷ar unitCount = 12;
            const m = html.match(/\bvar\s+unitCount\s*=\s*(\d+)\s*;/);
            if (m && m[1]) {
                const n = parseInt(m[1]);
                if (!Number.isNaN(n) && n >= 6 && n <= 20)
                    return n;
            }
            return 12;
        })();
        while ((m = tdRe.exec(html)) !== null) {
            const tag = m[0];
            const title = this.extractAttr(tag, 'title');
            if (!title)
                continue;
            const id = this.extractAttr(tag, 'id');
            const idMatch = id.match(/TD(\d+)[_](\d+)/i);
            if (!idMatch)
                continue;
            const a = parseInt(idMatch[1]);
            const b = parseInt(idMatch[2]);
            if (Number.isNaN(a) || Number.isNaN(b))
                continue;
            const rowspanStr = this.extractAttr(tag, 'rowspan');
            const rowspan = rowspanStr ? parseInt(rowspanStr) : 1;
            // 甯歌 EAMS锛歍D{row}_{col}锛宑ol 浠?1 寮€濮嬭〃绀哄懆涓€
            // AUST锛歍D{index}_{tableIndex}锛宼ableIndex 甯镐负 0锛寃eekday/unit 鍦?index 閲?
            let weekday = -1;
            let startClass = -1;
            let endClass = -1;
            if (b <= 1 && a >= 0) {
                // AUST 妯″紡锛坱ableIndex=0/1锛?
                weekday = Math.floor(a / austUnitCountGuess);
                startClass = a % austUnitCountGuess;
                endClass = startClass + Math.max(rowspan, 1) - 1;
            }
            else {
                // 鍏煎鑰佹ā寮?
                const row = a;
                const col = b;
                startClass = row;
                endClass = row + Math.max(rowspan, 1) - 1;
                weekday = col - 1;
            }
            // title 绀轰緥锛堜綘 Node 閲屼篃鐢ㄨ繃绫讳技绛栫暐锛夛細"楂樼瓑鏁板(202588_2_6) (寮犺€佸笀) (1-14,绗?-2鍛? 鏁欏"
            const nameMatch = title.match(/^(.*?)\(/);
            const name = nameMatch && nameMatch[1] ? nameMatch[1].trim() : title.trim();
            let teacher = '';
            const parenRe: RegExp = /\(([^()]+)\)/g;
            let pm: RegExpExecArray | null;
            const parens: string[] = [];
            while ((pm = parenRe.exec(title)) !== null) {
                if (pm[1])
                    parens.push(pm[1].trim());
            }
            if (parens.length >= 2)
                teacher = parens[1];
            else if (parens.length >= 1)
                teacher = parens[0];
            let weeks: number[] = [];
            // AUST 常见格式类似 "(1-14,教一楼109)"，这里只取逗号前的周次范围。
            const weekRangeMatch = title.match(/[(（]\s*(\d+\s*-\s*\d+(?:\s*,\s*\d+\s*-\s*\d+)*)\s*(?=[,，)）])/);
            if (weekRangeMatch && weekRangeMatch[1])
                weeks = this.parseWeekRange(weekRangeMatch[1]);
            if (weeks.length === 0 && parens.length > 0) {
                // 兜底：从所有括号内容里再找一次周次范围。
                for (let p of parens) {
                    if (/\d+\s*-\s*\d+/.test(p)) {
                        const head = p.split(/[，,]/)[0] || p;
                        weeks = this.parseWeekRange(head);
                        if (weeks.length > 0)
                            break;
                    }
                }
            }
            // 教室：优先从“周次,教室”的括号内容里取逗号后的部分。
            let classroom = '';
            const weekAndRoomParen = parens.find(p => /\d+\s*-\s*\d+/.test(p) && /[，,]/.test(p)) || '';
            if (weekAndRoomParen) {
                classroom = (weekAndRoomParen.split(/[，,]/).slice(1).join(',') || '').trim();
            }
            if (!classroom) {
                classroom = title.replace(/\([^)]*\)/g, '').replace(name, '').replace(/;+/g, ' ').trim();
            }
            if (weekday >= 0 && weekday <= 6 && startClass >= 0 && endClass >= startClass && weeks.length > 0) {
                lessons.push({
                    name,
                    teacher,
                    classroom,
                    week: weeks,
                    startClass,
                    endClass,
                    weekday,
                    ignore: false
                });
            }
        }
        if (lessons.length === 0) {
            // AUST 鍦烘櫙锛氶〉闈㈠彲鑳芥病鏈?infoTitle锛屼絾鏈?TD{row}_{col}锛屽唴瀹瑰湪 td 鍐呴儴鎴栧瓙鍏冪礌鐨?title 閲?
            // 鐢ㄦ洿瀹芥澗鐨勬柟寮忔寜鏍煎瓙瑙ｆ瀽
            const cellRe: RegExp = /<td\b([^>]*\bid\s*=\s*(?:"TD(\d+)[_](\d+)"|'TD(\d+)[_](\d+)')[^>]*)>([\s\S]*?)<\/td>/gi;
            // 璇婃柇锛氱粺璁?TD 鏍煎瓙鍛戒腑鏁帮紙鍙湪瑙ｆ瀽澶辫触鏃舵墦鍗颁竴娆★級
            try {
                let tdIdCount = 0;
                const tdIdOnlyRe: RegExp = /\bid\s*=\s*(?:"TD\d+_\d+"|'TD\d+_\d+')/gi;
                while (tdIdOnlyRe.exec(html) !== null)
                    tdIdCount++;
                austLogger.addLog('Network', 'parseEamsCourseTable debug: tdIdCount=' + tdIdCount +
                    ', hasInfoTitle(ci)=' + (/\binfoTitle\b/i.test(html) ? '1' : '0') +
                    ', hasTDId(ci)=' + (/\bid\s*=\s*(?:"TD\d+_\d+"|'TD\d+_\d+')/i.test(html) ? '1' : '0') +
                    ', htmlLen=' + (html ? html.length : 0));
            }
            catch (_) {
            }
            let cm: RegExpExecArray | null;
            let cellMatchCount = 0;
            const sampleTitles: string[] = [];
            while ((cm = cellRe.exec(html)) !== null) {
                cellMatchCount++;
                const attrs = cm[1] || '';
                const a = parseInt(cm[2] || cm[4] || '');
                const b = parseInt(cm[3] || cm[5] || '');
                const inner = cm[6] || '';
                if (Number.isNaN(a) || Number.isNaN(b))
                    continue;
                let weekday = -1;
                let startClass = -1;
                let endClass = -1;
                const rowspanStr = this.extractAttr(attrs, 'rowspan');
                const rowspan = rowspanStr ? parseInt(rowspanStr) : 1;
                if (b <= 1 && a >= 0) {
                    weekday = Math.floor(a / austUnitCountGuess);
                    startClass = a % austUnitCountGuess;
                    endClass = startClass + Math.max(rowspan, 1) - 1;
                }
                else {
                    const row = a;
                    const col = b;
                    weekday = col - 1;
                    startClass = row;
                    endClass = row + Math.max(rowspan, 1) - 1;
                }
                if (weekday < 0 || weekday > 6)
                    continue;
                // 浼樺厛鎷?td/title 鎴栧瓙鍏冪礌 title
                let title = this.extractAttr(attrs, 'title');
                if (!title) {
                    const subTitleMatch = inner.match(/\btitle\s*=\s*(?:"([^"]+)"|'([^']+)')/i);
                    if (subTitleMatch && subTitleMatch[1])
                        title = subTitleMatch[1];
                    else if (subTitleMatch && subTitleMatch[2])
                        title = subTitleMatch[2];
                }
                const text = (title && title.trim().length > 0) ? title.trim() : this.stripHtmlTags(inner);
                if (!text || text.trim().length === 0)
                    continue;
                if (sampleTitles.length < 3) {
                    sampleTitles.push('TD' + a + '_' + b + ' title=' + (title ? title.slice(0, 80) : '') + ' text=' + text.slice(0, 80));
                }
                // 瑙ｆ瀽鍛ㄦ锛氬 "1-16鍛? / "(1-16)" / "1-16,18-20鍛?
                let weeks: number[] = [];
                const weeksMatch = text.match(/(\d+\s*-\s*\d+(?:\s*,\s*\d+\s*-\s*\d+)*)\s*周/);
                if (weeksMatch && weeksMatch[1])
                    weeks = this.parseWeekRange(weeksMatch[1]);
                if (weeks.length === 0) {
                    const anyRange = text.match(/(\d+\s*-\s*\d+(?:\s*,\s*\d+\s*-\s*\d+)*)/);
                    if (anyRange && anyRange[1])
                        weeks = this.parseWeekRange(anyRange[1]);
                }
                if (weeks.length === 0) {
                    // 娌℃湁鍛ㄦ鏃讹紝瀹佸彲鍏堚€滃叏鍛ㄦ樉绀衡€濅篃涓嶈鐩存帴涓㈣锛堝悗闈㈠啀鎸夌湡瀹炴牸寮忔敹绱э級
                    weeks = [];
                    for (let i = 1; i <= 25; i++)
                        weeks.push(i);
                }
                // 瑙ｆ瀽璇剧▼鍚?鑰佸笀/鏁欏锛氫笉鍚屽鏍℃牸寮忓樊寮傚ぇ锛岃繖閲屽敖閲忓鏉?
                // 浼樺厛鍙栫涓€娈甸潪绌烘枃鏈綔涓鸿绋嬪悕
                const parts = text
                    .replace(/\r/g, '\n')
                    .replace(/\s*\n\s*/g, '\n')
                    .split('\n')
                    .map(p => p.trim())
                    .filter(p => p.length > 0);
                const name = (parts[0] || text).replace(/\([^)]*\)/g, '').trim();
                // 鑰佸笀锛氫粠鎷彿閲屾垨鍚€滆€佸笀鈥濈殑瀛楁閲屾壘
                let teacher = '';
                const parenRe2: RegExp = /\(([^()]+)\)/g;
                let pm2: RegExpExecArray | null;
                const parens: string[] = [];
                while ((pm2 = parenRe2.exec(text)) !== null) {
                    if (pm2[1])
                        parens.push(pm2[1].trim());
                }
                const teacherCandidate = parens.find(p => p.includes('鑰佸笀')) || (parens.length >= 2 ? parens[1] : (parens.length >= 1 ? parens[0] : ''));
                teacher = teacherCandidate || '';
                // 鏁欏锛氬父瑙佹槸鏈€鍚庝竴娈碉紝涓斾笉鍚€滃懆/绗?鑺?鑰佸笀鈥?
                let classroom = '';
                for (let i = parts.length - 1; i >= 0; i--) {
                    const p = parts[i];
                    if (p.includes('周') || p.includes('第') || p.includes('节') || p.includes('老师'))
                        continue;
                    if (p.length >= 2) {
                        classroom = p;
                        break;
                    }
                }
                lessons.push({
                    name: name || text,
                    teacher,
                    classroom,
                    week: weeks,
                    startClass,
                    endClass,
                    weekday,
                    ignore: false
                });
            }
            try {
                austLogger.addLog('Network', 'parseEamsCourseTable debug: cellMatchCount=' + cellMatchCount +
                    ', lessonCountAfterCellParse=' + lessons.length +
                    (sampleTitles.length > 0 ? (', samples=' + JSON.stringify(sampleTitles)) : ''));
            }
            catch (_) {
            }
        }
        if (lessons.length === 0 && /new\s+TaskActivity\s*\(/.test(html)) {
            const scripted = this.parseTaskActivityFromScript(html, austUnitCountGuess);
            if (scripted.length > 0) {
                try {
                    austLogger.addLog('Network', 'parseEamsCourseTable scriptMode hit: lessonCount=' + scripted.length);
                }
                catch (_) {
                }
                return {
                    lessons: scripted,
                    timeTable: this.getDefaultTimeTable(),
                    firstDay: this.getBestFirstDay(html)
                };
            }
        }
        if (lessons.length === 0)
            return undefined;
        return {
            lessons,
            timeTable: this.getDefaultTimeTable(),
            // 浼樺厛鎸夊骞村鏈熸帹鏂鏈熼鍛紝澶辫触鍐嶅厹搴?
            firstDay: this.getBestFirstDay(html)
        };
    }
    async getCurrentTermData(): Promise<TermInfo | undefined> {
        const mobileSession = await this.ensureMobileSession();
        if (mobileSession) {
            const semesters = await this.getMobileSemesterData(mobileSession);
            if (semesters) {
                const current = this.getMobileCurrentSemester(semesters);
                if (current) {
                    return {
                        academicYear: current.year ? current.year : '',
                        semester: current.name ? current.name : ''
                    };
                }
            }
        }
        if (!userData.cookies) {
            return undefined;
        }
        try {
            await this.ensureEamsBase();
            const result = await httpUtil.post(this.buildEamsUrl('/stdCurrentTerm.action'), {
                header: {
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0'
                }
            });
            const text = result.result.toString();
            const data = this.safeJsonParse(text);
            if (!data)
                return undefined;
            // 甯歌瀛楁鍚嶏細XN/XQ锛堣€佹帴鍙ｏ級锛宻choolYear/semester锛寉ear/term锛宯ame锛堝鏈熷悕锛?
            const academicYear = this.pickFirstString(data, ['XN', 'schoolYear', 'schoolyear', 'year', 'academicYear']);
            let semester = this.pickFirstString(data, ['XQ', 'semester', 'term', 'name', 'semesterName']);
            if (semester.includes('第'))
                semester = semester.replace(/[^\d]/g, '');
            return { academicYear, semester };
        }
        catch (e) {
            austLogger.addLog('Network', 'getCurrentTermData fail! ' + JSON.stringify(e));
            return undefined;
        }
    }

    async getFreeRoomFilterData(): Promise<FreeRoomFilterData | undefined> {
        const mobileSession = await this.ensureMobileSession();
        if (!mobileSession) {
            return undefined;
        }
        const semesters = await this.getMobileSemesterData(mobileSession);
        if (!semesters) {
            return undefined;
        }
        const current = this.getMobileCurrentSemester(semesters);
        if (!current || !current.id) {
            return undefined;
        }
        const filters = await Promise.all([
            this.getMobileLessonTimeTable(mobileSession, current.id),
            mobileJwClient.getCampusBuildings(mobileSession),
            mobileJwClient.getRoomBorrowMaxUnit(mobileSession, current.id)
        ]);
        if (mobileSession !== userData.mobileSession) {
            return undefined;
        }
        const timeTable = filters[0];
        const buildings = this.mapMobileFreeRoomBuildings(filters[1]);
        const maxUnitResult = filters[2];
        const reported = Number(maxUnitResult?.max_unit);
        const lastUnit = Number(timeTable[timeTable.length - 1]?.index);
        const maxUnit = Number.isInteger(reported) && reported > 0 && reported <= 24 ? reported : (lastUnit || 12);
        return {
            buildings: buildings,
            timeTable: timeTable,
            maxUnit: maxUnit
        };
    }

    async getRoomOccupancy(date: string, buildingId: string): Promise<FreeRoomItem[] | undefined> {
        const session = await this.ensureMobileSession();
        if (!session || !buildingId.trim() || !this.parseMobileDate(date)) {
            return undefined;
        }
        const days = await mobileJwClient.getRoomOccupancy(session, date, buildingId);
        if (!Array.isArray(days) || session !== userData.mobileSession) {
            return undefined;
        }
        const result: FreeRoomItem[] = [];
        for (const day of days) {
            if (day.date && day.date !== date) {
                continue;
            }
            for (const room of day.rooms || []) {
                const mapped = this.mapMobileFreeRoom(room);
                if (mapped.name.trim() && mapped.occupyUnits.length > 0) {
                    result.push(mapped);
                }
            }
        }
        return result.sort((left: FreeRoomItem, right: FreeRoomItem): number =>
            (left.buildingName + left.name).localeCompare(right.buildingName + right.name));
    }

    async getFreeRooms(query: FreeRoomQuery): Promise<FreeRoomItem[] | undefined> {
        if (!query.buildingId.trim() || !query.date.trim()) {
            return [];
        }
        const rooms = await this.getRoomOccupancy(query.date, query.buildingId);
        if (!rooms) {
            return undefined;
        }
        const result: FreeRoomItem[] = [];
        const keyword = query.roomName.trim().toLowerCase();
        for (const room of rooms) {
            if (room.name.toLowerCase().includes(keyword) &&
                this.isRoomFree(room.occupyUnits, query.startUnit, query.endUnit)) {
                room.startUnit = query.startUnit;
                room.endUnit = query.endUnit;
                result.push(room);
            }
        }
        return result;
    }

    async getUserInfo(): Promise<UserInfo | undefined> {
        const mobileSession = await this.ensureMobileSession();
        if (mobileSession) {
            const detail = await this.getMobileProfileDetail(mobileSession);
            if (mobileSession !== userData.mobileSession) {
                return undefined;
            }
            const info = this.mobileProfileToUserInfo(mobileSession, detail);
            this.mergeUserInfo(info, userData.userInfo);
            this.saveUserInfo(info);
            return info;
        }
        if (!userData.cookies) {
            return undefined;
        }
        try {
            await this.ensureEamsBase();
            const userInfo = getEmptyUserInfo();
            const primaryUrl = this.buildEamsUrl('/stdBasicInfo.action');
            try {
                const resp = await httpUtil.post(primaryUrl, {
                    header: {
                        'Cookie': userData.cookies,
                        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0'
                    }
                });
                const text = resp.result.toString();
                const json = this.safeJsonParse(text);
                if (json && resp.responseCode === 200) {
                    userInfo.id = this.pickFirstString(json, ['ID', 'id', 'userId', 'stdId']);
                    userInfo.name = this.pickFirstString(json, ['XM', 'name', 'userName', 'stdName']);
                    userInfo.studentId = this.pickFirstString(json, ['XH', 'studentId', 'code', 'stdCode']);
                    userInfo.grade = this.pickFirstString(json, ['NJMC', 'grade', 'gradeName']);
                    userInfo.major = this.pickFirstString(json, ['ZYMC', 'major', 'majorName']);
                    userInfo.college = this.pickFirstString(json, ['YXMC', 'college', 'department', 'departmentName']);
                    userInfo.class = this.pickFirstString(json, ['BJMC', 'class', 'className']);
                }
                else {
                    this.logHttpSummary('Network', 'POST', primaryUrl, resp.responseCode, text, 'getUserInfo primary fallback');
                    this.mergeUserInfo(userInfo, this.parseUserInfoFromHtml(text));
                }
            }
            catch (innerError) {
                austLogger.addLog('Network', 'getUserInfo primary fail! ' + JSON.stringify(innerError));
            }
            const fallbackPaths: string[] = [
                '/security/my.action',
                '/stdDetail.action',
                '/stdInfoApply.action',
                '/myPlanCompl.action'
            ];
            for (let i = 0; i < fallbackPaths.length; i++) {
                if (userInfo.studentId && userInfo.name && userInfo.college && userInfo.major && userInfo.grade && userInfo.class) {
                    break;
                }
                const url = this.buildEamsUrl(fallbackPaths[i]);
                try {
                    const resp = await httpUtil.get(url, {
                        header: {
                            'Cookie': userData.cookies,
                            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                            'Referer': this.buildEamsUrl('/home.action')
                        }
                    });
                    const text = resp.result.toString();
                    const parsed = this.parseUserInfoFromHtml(text);
                    if (parsed) {
                        this.mergeUserInfo(userInfo, parsed);
                    }
                    else if (resp.responseCode !== 200) {
                        this.logHttpSummary('Network', 'GET', url, resp.responseCode, text, 'getUserInfo fallback parse empty');
                    }
                }
                catch (_) {
                }
            }
            if (!this.hasUsefulUserInfo(userInfo))
                return undefined;
            userData.userInfo = userInfo;
            return userInfo;
        }
        catch (e) {
            austLogger.addLog('Network', 'getUserInfo fail! ' + JSON.stringify(e));
            return undefined;
        }
    }
    async getUserProfileDetail(): Promise<UserProfileDetail | undefined> {
        const mobileSession = await this.ensureMobileSession();
        if (mobileSession) {
            const mobileDetail = await this.getMobileProfileDetail(mobileSession);
            if (mobileSession !== userData.mobileSession) {
                return undefined;
            }
            if (mobileDetail) {
                const info = this.mobileProfileToUserInfo(mobileSession, mobileDetail);
                this.mergeUserInfo(info, userData.userInfo);
                this.saveUserInfo(info);
            }
            if (mobileDetail || !userData.cookies || userData.cookies.trim().length === 0) {
                return mobileDetail;
            }
        }
        let summary: UserInfo = userData.userInfo;
        if ((!summary.studentId || !summary.name) && userData.cookies) {
            const refreshedUserInfo = await this.getUserInfo();
            if (refreshedUserInfo)
                summary = refreshedUserInfo;
        }
        const detail = getEmptyUserProfileDetail();
        const parseProfileHtml = (rawHtml: string): void => {
            const normalizedHtml = this.unwrapPossiblyJsonWrappedHtml(rawHtml);
            if (!normalizedHtml)
                return;
            const tableHtml = this.extractTableHtmlById(normalizedHtml, 'studentInfoTb');
            const sourceHtml = tableHtml || normalizedHtml;
            const rowRe: RegExp = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
            let rowMatched: RegExpExecArray | null = rowRe.exec(sourceHtml);
            while (rowMatched !== null) {
                const rowHtml = rowMatched[1] || '';
                const cellRe: RegExp = /<t[dh]\b[^>]*>([\s\S]*?)<\/t[dh]>/gi;
                const cells: string[] = [];
                let cellMatched: RegExpExecArray | null = cellRe.exec(rowHtml);
                while (cellMatched !== null) {
                    cells.push(cellMatched[1] || '');
                    cellMatched = cellRe.exec(rowHtml);
                }
                if (cells.length >= 2) {
                    for (let i = 0; i + 1 < cells.length; i += 2) {
                        const label = this.cleanHtmlText(cells[i]);
                        const value = this.cleanHtmlText(cells[i + 1]);
                        const key = this.resolveProfileField(label);
                        this.assignProfileField(detail, key, value);
                    }
                }
                rowMatched = rowRe.exec(sourceHtml);
            }
        };
        try {
            await this.ensureEamsBase();
            const candidatePaths: string[] = ['/stdInfoApply.action', '/stdDetail.action'];
            for (let i = 0; i < candidatePaths.length; i++) {
                if (detail.name || detail.studentId || detail.college || detail.major)
                    break;
                const path = candidatePaths[i];
                try {
                    const resp = await httpUtil.get(this.buildEamsUrl(path), {
                        header: {
                            'Cookie': userData.cookies,
                            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                            'Referer': this.buildEamsUrl('/home.action')
                        }
                    });
                    parseProfileHtml(resp.result.toString());
                }
                catch (_) {
                }
            }
            if (!detail.name && !detail.studentId && !detail.college && !detail.major) {
                for (let i = 0; i < candidatePaths.length; i++) {
                    const path = candidatePaths[i];
                    try {
                        const resp = await httpUtil.post(this.buildEamsUrl(path), {
                            header: {
                                'Cookie': userData.cookies,
                                'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                                'Referer': this.buildEamsUrl('/home.action')
                            }
                        });
                        parseProfileHtml(resp.result.toString());
                    }
                    catch (_) {
                    }
                    if (detail.name || detail.studentId || detail.college || detail.major)
                        break;
                }
            }
            this.fillProfileSummary(detail, summary);
            const hasAnyData = !!(detail.name || detail.studentId || detail.college || detail.major ||
                detail.grade || detail.class || detail.enrollmentDate || detail.studentStatus);
            return hasAnyData ? detail : undefined;
        }
        catch (e) {
            austLogger.addLog('Network', 'getUserProfileDetail fail! ' + JSON.stringify(e));
            this.fillProfileSummary(detail, summary);
            const hasAnyData = !!(detail.name || detail.studentId || detail.college || detail.major ||
                detail.grade || detail.class || detail.enrollmentDate || detail.studentStatus);
            return hasAnyData ? detail : undefined;
        }
    }
    private async mobileGrades(session: MobileJwSession): Promise<MobileJwGradeResponse | undefined> {
        if (this.gradeTask) {
            return this.gradeTask;
        }
        const task = mobileJwClient.getGrades(session);
        this.gradeTask = task;
        try {
            return await task;
        } finally {
            if (this.gradeTask === task) {
                this.gradeTask = undefined;
            }
        }
    }

    async getAcademicInfo(): Promise<AcademicInfo | undefined> {
        if (this.academicTask) {
            return this.academicTask;
        }
        const task = this.fetchAcademicInfo();
        this.academicTask = task;
        try {
            const result = await task;
            return this.academicTask === task ? result : undefined;
        } finally {
            if (this.academicTask === task) {
                this.academicTask = undefined;
            }
        }
    }

    private async fetchAcademicInfo(): Promise<AcademicInfo | undefined> {
        const session = await this.ensureMobileSession();
        if (session) {
            const data = await Promise.all([this.mobileGrades(session), mobileJwClient.getCoursePlan(session)]);
            const grades = data[0];
            const plan = data[1];
            if (session !== userData.mobileSession) {
                return undefined;
            }
            // 成绩加载失败时，不能把培养方案中的全部课程判为未修。
            if (grades && Array.isArray(grades.semester_lessons)) {
                const progress = plan ? this.mapMobileCoursePlan(plan, grades) : undefined;
                if (progress) {
                    return progress;
                }
                if (!userData.cookies) {
                    return this.getAcademicInfoFromMobileGrades(grades);
                }
            }
        }
        if (!userData.cookies) {
            return undefined;
        }
        try {
            await this.ensureEamsBase();
            if ((!userData.userInfo.studentId || userData.userInfo.studentId.trim().length === 0) && userData.cookies) {
                try {
                    await this.getUserInfo();
                }
                catch (_) {
                }
            }
            const result: AcademicInfo = {
                credit: 0,
                totalCredit: 0,
                subject: 0,
                totalSubject: 0,
                remainingCredit: -1,
                remainingSubject: -1,
                completedModuleCount: 0,
                totalModuleCount: 0,
                progressPercent: -1,
                gpa: 0,
                gpaTotalRank: 0,
                gpaRank: 0,
                auditResult: '',
                auditTime: '',
                auditRemark: '',
                moduleItems: []
            };
            const chooseBetterScore = (next: ScoreItem, prev: ScoreItem): boolean => {
                const nextPass = this.isPassedText(next.score || '');
                const prevPass = this.isPassedText(prev.score || '');
                if (nextPass && !prevPass)
                    return true;
                if (!nextPass && prevPass)
                    return false;
                const nextValue = this.parseNumberFromText(next.score || '');
                const prevValue = this.parseNumberFromText(prev.score || '');
                if (nextValue !== undefined && prevValue !== undefined)
                    return nextValue > prevValue;
                if (nextValue !== undefined && prevValue === undefined)
                    return true;
                return false;
            };
            const applyPlanInfo = (planInfo: AcademicInfo | undefined): void => {
                if (!planInfo)
                    return;
                result.credit = parseFloat(planInfo.credit.toFixed(2));
                result.totalCredit = parseFloat(planInfo.totalCredit.toFixed(2));
                result.remainingCredit = parseFloat(Math.max(planInfo.remainingCredit, 0).toFixed(2));
                result.remainingSubject = Math.max(planInfo.remainingSubject, 0);
                result.completedModuleCount = planInfo.completedModuleCount;
                result.totalModuleCount = planInfo.totalModuleCount;
                result.progressPercent = planInfo.progressPercent;
                if (planInfo.subject > 0)
                    result.subject = planInfo.subject;
                if (planInfo.totalSubject > 0) {
                    result.totalSubject = planInfo.totalSubject;
                }
                else if (result.subject > 0 && result.remainingSubject >= 0) {
                    result.totalSubject = Math.max(result.totalSubject, result.subject + result.remainingSubject);
                }
                else if (result.remainingSubject >= 0 && result.totalSubject <= 0) {
                    result.totalSubject = result.remainingSubject;
                }
                if (planInfo.gpa > 0)
                    result.gpa = planInfo.gpa;
                if (planInfo.auditResult.trim().length > 0)
                    result.auditResult = planInfo.auditResult;
                if (planInfo.auditTime.trim().length > 0)
                    result.auditTime = planInfo.auditTime;
                if (planInfo.auditRemark.trim().length > 0)
                    result.auditRemark = planInfo.auditRemark;
                if (planInfo.moduleItems.length > 0) {
                    const moduleItems: AcademicModuleItem[] = [];
                    planInfo.moduleItems.forEach((module: AcademicModuleItem) => {
                        const courses: AcademicCourseDetail[] = [];
                        module.courses.forEach((course: AcademicCourseDetail) => {
                            const courseItem: AcademicCourseDetail = {
                                id: course.id,
                                courseCode: course.courseCode,
                                subject: course.subject,
                                requiredCredit: course.requiredCredit,
                                earnedCredit: course.earnedCredit,
                                score: course.score,
                                passText: course.passText,
                                passed: course.passed,
                                notes: course.notes
                            };
                            courses.push(courseItem);
                        });
                        const moduleItem: AcademicModuleItem = {
                            title: module.title,
                            parentTitle: module.parentTitle,
                            totalCredit: module.totalCredit,
                            completedCredit: module.completedCredit,
                            remainingCredit: module.remainingCredit,
                            remainingSubject: module.remainingSubject,
                            isTopLevel: module.isTopLevel,
                            courses: courses
                        };
                        moduleItems.push(moduleItem);
                    });
                    result.moduleItems = moduleItems;
                }
            };
            let planLoaded = false;
            const planUrl = this.buildEamsUrl('/myPlanCompl.action');
            try {
                const planResp = await httpUtil.get(planUrl, {
                    header: {
                        'Cookie': userData.cookies,
                        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                        'Referer': this.buildEamsUrl('/home.action')
                    }
                });
                const planText = planResp.result.toString();
                const parsedPlan = this.parseAcademicPlanInfo(planText);
                if (parsedPlan) {
                    applyPlanInfo(parsedPlan);
                    planLoaded = true;
                }
                else {
                    this.logHttpSummary('Network', 'GET', planUrl, planResp.responseCode, planText, 'getAcademicInfo plan parse empty');
                }
            }
            catch (_) {
            }
            if (!planLoaded) {
                try {
                    const planResp = await httpUtil.post(planUrl, {
                        header: {
                            'Cookie': userData.cookies,
                            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                            'Referer': this.buildEamsUrl('/home.action')
                        }
                    });
                    const planText = planResp.result.toString();
                    const parsedPlan = this.parseAcademicPlanInfo(planText);
                    if (parsedPlan) {
                        applyPlanInfo(parsedPlan);
                        planLoaded = true;
                    }
                    else {
                        this.logHttpSummary('Network', 'POST', planUrl, planResp.responseCode, planText, 'getAcademicInfo plan post parse empty');
                    }
                }
                catch (_) {
                }
            }
            if (result.subject <= 0 || result.totalSubject <= 0) {
                const scoreGroups = await this.getScores();
                if (scoreGroups && scoreGroups.length > 0) {
                    const bestByCourse = new Map<string, ScoreItem>();
                    for (let gi = 0; gi < scoreGroups.length; gi++) {
                        const group = scoreGroups[gi];
                        for (let si = 0; si < group.list.length; si++) {
                            const item = group.list[si];
                            const key = `${item.term || ''}|${item.subject || ''}`;
                            const prev = bestByCourse.get(key);
                            if (!prev || chooseBetterScore(item, prev)) {
                                bestByCourse.set(key, item);
                            }
                        }
                    }
                    let totalSubject = 0;
                    let passedSubject = 0;
                    let totalCredit = 0;
                    let passedCredit = 0;
                    bestByCourse.forEach((item) => {
                        totalSubject += 1;
                        const credit = Number.isFinite(item.credit) ? item.credit : 0;
                        if (credit > 0)
                            totalCredit += credit;
                        if (this.isPassedText(item.score || '')) {
                            passedSubject += 1;
                            if (credit > 0)
                                passedCredit += credit;
                        }
                    });
                    if (result.subject <= 0)
                        result.subject = passedSubject;
                    if (result.totalSubject <= 0)
                        result.totalSubject = totalSubject;
                    if (result.credit <= 0)
                        result.credit = parseFloat(passedCredit.toFixed(2));
                    if (result.totalCredit <= 0)
                        result.totalCredit = parseFloat(totalCredit.toFixed(2));
                }
            }
            const parsePairByKeywords = (source: string, keywords: string[]): number[] | undefined => {
                const s = source || '';
                for (let i = 0; i < keywords.length; i++) {
                    const re = new RegExp(keywords[i] + '[^\\d]{0,60}(\\d+(?:\\.\\d+)?)\\s*(?:\\/|\\uff0f)\\s*(\\d+(?:\\.\\d+)?)', 'i');
                    const m = s.match(re);
                    if (m && m[1] && m[2]) {
                        const left = parseFloat(m[1]);
                        const right = parseFloat(m[2]);
                        if (!Number.isNaN(left) && !Number.isNaN(right))
                            return [left, right];
                    }
                }
                return undefined;
            };
            const applyDetailText = (detailText: string): void => {
                const creditPair = parsePairByKeywords(detailText, [
                    '\\u5df2\\u4fee\\u5b66\\u5206',
                    '\\u5df2\\u83b7\\u5f97\\u5b66\\u5206',
                    '\\u5df2\\u83b7\\u5b66\\u5206',
                    '\\u4fee\\u5f97\\u5b66\\u5206',
                    'credit'
                ]);
                if (creditPair && result.totalCredit <= 0) {
                    result.credit = creditPair[0];
                    result.totalCredit = creditPair[1];
                }
                const subjectPair = parsePairByKeywords(detailText, [
                    '\\u5df2\\u4fee\\u8bfe\\u7a0b',
                    '\\u5df2\\u4fee\\u95e8\\u6570',
                    '\\u5df2\\u5b8c\\u6210\\u8bfe\\u7a0b',
                    '\\u8bfe\\u7a0b\\u6570',
                    'subject'
                ]);
                if (subjectPair && result.totalSubject <= 0) {
                    result.subject = Math.floor(subjectPair[0]);
                    result.totalSubject = Math.floor(subjectPair[1]);
                }
                if (result.gpa <= 0) {
                    const gpaMatch = detailText.match(/(?:GPA|\u7ee9\u70b9|grade\s*point)[^\d]{0,20}(\d+(?:\.\d+)?)/i);
                    if (gpaMatch && gpaMatch[1]) {
                        const gpa = parseFloat(gpaMatch[1]);
                        if (!Number.isNaN(gpa))
                            result.gpa = gpa;
                    }
                }
                const rankMatch = detailText.match(/(?:\u6392\u540d|\u540d\u6b21|rank)[^\d]{0,20}(\d+)\s*(?:\/|\uff0f)\s*(\d+)/i);
                if (rankMatch && rankMatch[1] && rankMatch[2]) {
                    const rank = parseInt(rankMatch[1], 10);
                    const total = parseInt(rankMatch[2], 10);
                    if (!Number.isNaN(rank) && !Number.isNaN(total) && total > 0) {
                        result.gpaRank = rank;
                        result.gpaTotalRank = total;
                    }
                }
            };
            if (result.gpa <= 0 || result.totalCredit <= 0 || result.totalSubject <= 0) {
                const detailPaths: string[] = ['/stdDetail.action', '/stdInfoApply.action'];
                for (let i = 0; i < detailPaths.length; i++) {
                    if (result.gpa > 0 && result.totalCredit > 0 && result.totalSubject > 0)
                        break;
                    const url = this.buildEamsUrl(detailPaths[i]);
                    try {
                        const detailResp = await httpUtil.get(url, {
                            header: {
                                'Cookie': userData.cookies,
                                'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                                'Referer': this.buildEamsUrl('/home.action')
                            }
                        });
                        applyDetailText(this.stripHtmlTags(detailResp.result.toString()));
                    }
                    catch (_) {
                    }
                }
            }
            if ((result.gpa <= 0 || result.totalCredit <= 0 || result.totalSubject <= 0) && !planLoaded) {
                try {
                    const detailUrl = this.buildEamsUrl('/stdDetail.action');
                    const detailResp = await httpUtil.post(detailUrl, {
                        header: {
                            'Cookie': userData.cookies,
                            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0'
                        }
                    });
                    const detailText = this.stripHtmlTags(detailResp.result.toString());
                    applyDetailText(detailText);
                    if (result.gpa <= 0 && result.totalCredit <= 0 && result.totalSubject <= 0) {
                        this.logHttpSummary('Network', 'POST', detailUrl, detailResp.responseCode, detailResp.result.toString(), 'getAcademicInfo detail post parse empty');
                    }
                }
                catch (_) {
                }
            }
            if (result.totalCredit < result.credit)
                result.totalCredit = result.credit;
            if (result.totalSubject < result.subject)
                result.totalSubject = result.subject;
            if (result.remainingCredit >= 0 && result.totalCredit <= 0 && result.credit > 0) {
                result.totalCredit = parseFloat((result.credit + result.remainingCredit).toFixed(2));
            }
            if (result.remainingSubject >= 0 && result.totalSubject <= 0 && result.subject > 0) {
                result.totalSubject = result.subject + result.remainingSubject;
            }
            const hasAnyData = result.totalCredit > 0 || result.totalSubject > 0 || result.gpa > 0 ||
                result.remainingCredit >= 0 || result.totalModuleCount > 0 ||
                (result.gpaRank > 0 && result.gpaTotalRank > 0);
            return hasAnyData ? result : undefined;
        }
        catch (e) {
            austLogger.addLog('Network', 'getAcademicInfo fail! ' + JSON.stringify(e));
            return undefined;
        }
    }
    async getNotices(): Promise<NoticeItem[] | undefined> {
        try {
            const data = await httpUtil.post(this.buildEamsUrl('/notice.action'), {
                header: {
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0'
                }
            });
            const text = data.result.toString();
            const json = this.safeJsonParse(text);
            if (json) {
                const content = this.getProp(json, 'content');
                if (!Array.isArray(content)) {
                    // notice.action 寰堝彲鑳借繑鍥?HTML锛涜繖閲屽厛杩斿洖绌烘暟缁勯伩鍏嶉〉闈㈠穿鎺?
                    return [];
                }
                const noticeList: NoticeItem[] = [];
                const list = content as object[];
                list.forEach((it) => {
                    if (!it || typeof it !== 'object' || Array.isArray(it))
                        return;
                    const row = it as object;
                    noticeList.push({
                        id: (() => {
                            const v = this.getProp(row, 'id');
                            return typeof v === 'string' ? v : String(Math.random());
                        })(),
                        title: (() => {
                            const t = this.getProp(row, 'title');
                            if (typeof t === 'string')
                                return t;
                            const bt = this.getProp(row, 'bt');
                            return typeof bt === 'string' ? bt : '';
                        })(),
                        context: (() => {
                            const c = this.getProp(row, 'context');
                            if (typeof c === 'string')
                                return c;
                            const nr = this.getProp(row, 'nr');
                            return typeof nr === 'string' ? nr : '';
                        })(),
                        time: (() => {
                            const tm = this.getProp(row, 'time');
                            if (typeof tm === 'string')
                                return tm;
                            const fssj = this.getProp(row, 'fssj');
                            return typeof fssj === 'string' ? fssj : '';
                        })()
                    });
                });
                return noticeList;
            }
            return [];
        }
        catch (e) {
            austLogger.addLog('Network', 'getNotices fail! ' + JSON.stringify(e));
            return undefined;
        }
    }
    async getLessonData(): Promise<LessonData | undefined> {
        if (this.lessonTask) {
            return this.lessonTask;
        }
        const task = this.fetchLessonData();
        this.lessonTask = task;
        try {
            const data = await task;
            return this.lessonTask === task ? data : undefined;
        } finally {
            if (this.lessonTask === task) {
                this.lessonTask = undefined;
            }
        }
    }

    private async fetchLessonData(): Promise<LessonData | undefined> {
        const mobileSession = await this.ensureMobileSession();
        if (mobileSession) {
            const result = await this.getLessonDataFromMobile(mobileSession);
            if (result || !userData.cookies || mobileSession !== userData.mobileSession) {
                return result;
            }
        }
        // 鍏滃簳锛氭煇浜涙椂鏈轰細鍑虹幇 userData 鏈強鏃跺埛鏂扮殑鎯呭喌锛岃繖閲屼粠 preferences 鍐嶅悓姝ヤ竴娆?
        if (!userData.cookies || userData.cookies.trim().length === 0) {
            try {
                const stored = preferencesUtil.getPreferencesValue('aust', 'cookies', '') as string;
                if (stored && stored.trim().length > 0) {
                    userData.cookies = stored.trim();
                }
            }
            catch (_) {
            }
        }
        // 鐪熸満浼樺厛鐢?WebView 鎶撳埌鐨?HTML锛堢粫寮€ @ohos.net.http 鐩磋繛 jwgl 澶辫触锛?
        const cachedHtml = this.unwrapPossiblyJsonWrappedHtml(this.getCachedCourseTableHtml());
        const cachedRaw = this.unwrapPossiblyJsonWrappedHtml(this.getCachedCourseTableHtmlRaw());
        if (!userData.cookies && !cachedHtml && !cachedRaw) {
            return undefined;
        }
        if (cachedHtml.length > 0) {
            let parsed = this.parseEamsCourseTable(cachedHtml);
            if (!parsed) {
                try {
                    austLogger.addLog('Network', 'parseEamsCourseTable(cache) -> undefined');
                }
                catch (_) {
                }
                // 鍏抽敭鍏滃簳锛歝ache 鍙兘琚€渓ooksLikeCourseTable鈥濊繃婊ゆ垚浜嗗叾瀹冮〉闈紝
                // 浣?raw 閲屼粛鍙兘淇濈暀浜嗙湡姝ｇ殑璇捐〃 HTML銆傝繖閲屾棤鏉′欢灏濊瘯 raw銆?
                if (cachedRaw.length > 0) {
                    try {
                        const parsedRaw = this.parseEamsCourseTable(cachedRaw);
                        if (parsedRaw)
                            return parsedRaw;
                        austLogger.addLog('Network', 'parseEamsCourseTable(raw-after-cache-fail) -> undefined');
                    }
                    catch (_) {
                    }
                }
                try {
                    const rowRe: RegExp = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
                    const cellRe: RegExp = /<td\b[^>]*>([\s\S]*?)<\/td>/gi;
                    let rm: RegExpExecArray | null;
                    const extracted: LessonItem[] = [];
                    while ((rm = rowRe.exec(cachedHtml)) !== null) {
                        const row = rm[1] || '';
                        const cells: string[] = [];
                        let cm: RegExpExecArray | null;
                        while ((cm = cellRe.exec(row)) !== null) {
                            const raw = (cm[1] || '').replace(/<[^>]+>/g, '').replace(/&nbsp;/g, ' ').trim();
                            if (raw.length > 0)
                                cells.push(raw);
                        }
                        if (cells.length < 5)
                            continue;
                        const joined = cells.join(' ');
                        const weekday = this.parseWeekdayFromText(joined);
                        const range = this.parseClassRangeFromText(joined);
                        if (weekday < 0 || range.length !== 2)
                            continue;
                        const weeksMatch = joined.match(/(\d+\s*-\s*\d+(?:\s*,\s*\d+\s*-\s*\d+)*)\s*周/);
                        const weeks = weeksMatch && weeksMatch[1] ? this.parseWeekRange(weeksMatch[1]) : [];
                        if (weeks.length === 0)
                            continue;
                        const name = (cells[1] || cells[0] || '').trim();
                        const teacher = (cells.find(t => t.includes('鑰佸笀')) || '').trim();
                        extracted.push({
                            name,
                            teacher,
                            classroom: '',
                            week: weeks,
                            startClass: range[0],
                            endClass: range[1],
                            weekday,
                            ignore: false
                        });
                    }
                    if (extracted.length > 0) {
                        parsed = { lessons: extracted, timeTable: this.getDefaultTimeTable(), firstDay: this.getBestFirstDay(cachedHtml) };
                    }
                }
                catch (_) {
                }
            }
            if (parsed)
                return parsed;
            // 缂撳瓨閲屾湁鍐呭浣嗚В鏋愪笉鍒拌绋嬫椂锛屽厛璧扮洿杩炶矾寰勶紝鏈€鍚庡啀鐖櫕鍏滃簳
            let viaCrawlerAfterParseFail: LessonData | undefined = undefined;
            const replayByForm1 = await this.fetchLessonDataByReplayingCourseTableForm(cachedHtml);
            if (replayByForm1)
                return replayByForm1;
            const replayByForm2 = await this.fetchLessonDataByReplayingCourseTableForm(cachedRaw);
            if (replayByForm2)
                return replayByForm2;
            const q1 = this.extractCourseTableQueryFromHtml(cachedHtml);
            if (q1.length > 0) {
                const parsedByQuery1 = await this.fetchAndParseCourseTableByQuery(q1);
                if (parsedByQuery1)
                    return parsedByQuery1;
            }
            const q2 = this.extractCourseTableQueryFromHtml(cachedRaw);
            if (q2.length > 0 && q2 !== q1) {
                const parsedByQuery2 = await this.fetchAndParseCourseTableByQuery(q2);
                if (parsedByQuery2)
                    return parsedByQuery2;
            }
            // 鏈€鍚庡厹搴曪細浠庤绋嬪垪琛ㄧ殑 taskTable.action 閾炬帴閫愪釜鎷夎鎯呰В鏋?
            const fromTaskLinks1 = await this.fetchLessonDataFromTaskLinks(cachedHtml);
            if (fromTaskLinks1)
                return fromTaskLinks1;
            const fromTaskLinks2 = await this.fetchLessonDataFromTaskLinks(cachedRaw);
            if (fromTaskLinks2)
                return fromTaskLinks2;
            viaCrawlerAfterParseFail = await this.getLessonDataViaCrawler();
            if (viaCrawlerAfterParseFail)
                return viaCrawlerAfterParseFail;
        }
        // 濡傛灉 courseTableHtml 涓虹┖锛屼絾 raw 閲岀枒浼兼湁缃戞牸璇捐〃锛屽皾璇曠敤 raw 瑙ｆ瀽涓€娆★紙閬垮厤鍒ゅ畾杩囦弗瀵艰嚧瀹屽叏涓嶈В鏋愶級
        if (cachedHtml.length === 0 && cachedRaw.length > 0) {
            try {
                const rawLooksLikeCourseTable = cachedRaw.includes('infoTitle') || cachedRaw.includes('TD');
                if (rawLooksLikeCourseTable) {
                    const parsed = this.parseEamsCourseTable(cachedRaw);
                    if (parsed)
                        return parsed;
                    austLogger.addLog('Network', 'parseEamsCourseTable(raw) -> undefined');
                }
            }
            catch (_) {
            }
            const replayRaw = await this.fetchLessonDataByReplayingCourseTableForm(cachedRaw);
            if (replayRaw)
                return replayRaw;
        }
        // 鏃犵紦瀛樺満鏅細鍏堢敤鈥滆〃鍗曢噸鏀锯€濈洿杩烇紙浼氳嚜鍔ㄩ鍙?ids/semester 绛夊弬鏁帮級锛屽啀璧版渶鏈熬 GET 鍏滃簳
        try {
            const replayNoCache = await this.fetchLessonDataByReplayingCourseTableForm('');
            if (replayNoCache)
                return replayNoCache;
        }
        catch (_) {
        }
        // 鏈湴缂撳瓨娌℃湁鍙敤璇捐〃鏃讹紝浼樺厛鐩磋繛鏁欏姟锛屽け璐ュ悗鍐嶅皾璇曟湰鍦扮埇铏厹搴?
        try {
            const pre = await httpUtil.get(this.buildCourseTableUrl('/courseTableForStd.action'), {
                header: {
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                    'Referer': this.buildEamsUrl('/home.action'),
                    'Origin': this.getCurrentOrigin(),
                    'X-Requested-With': 'XMLHttpRequest'
                }
            });
            const preHtml = pre.result.toString();
            const preParsed = this.parseEamsCourseTable(preHtml);
            if (preParsed)
                return preParsed;
            const replayFromPre = await this.fetchLessonDataByReplayingCourseTableForm(preHtml);
            if (replayFromPre)
                return replayFromPre;
            const data = await httpUtil.get(this.buildCourseTableUrl('/courseTableForStd!courseTable.action'), {
                header: {
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                    'Referer': this.buildEamsUrl('/courseTableForStd.action'),
                    'Origin': this.getCurrentOrigin(),
                    'X-Requested-With': 'XMLHttpRequest'
                }
            });
            const directHtml = data.result.toString();
            const parsedDirect = this.parseEamsCourseTable(directHtml);
            if (parsedDirect)
                return parsedDirect;
            const replayFromDirect = await this.fetchLessonDataByReplayingCourseTableForm(directHtml);
            if (replayFromDirect)
                return replayFromDirect;
            return undefined;
        }
        catch (e) {
            austLogger.addLog('Network', 'getLessonData direct fail! ' + JSON.stringify(e));
            // 鐩磋繛 jwgl 缁忓父鍥犵綉缁滄爤闂澶辫触锛坈url_code=7/os_errno=111锛夛紝杩欓噷鑷姩闄嶇骇璧版湰鍦扮埇铏?
            const viaCrawler = await this.getLessonDataViaCrawler();
            if (viaCrawler)
                return viaCrawler;
            return undefined;
        }
    }
    async getScores(): Promise<ScoreGroup[] | undefined> {
        const mobileSession = await this.ensureMobileSession();
        if (mobileSession) {
            const mobileGrades = await this.mobileGrades(mobileSession);
            if (mobileSession !== userData.mobileSession) {
                return undefined;
            }
            if (mobileGrades) {
                const mapped = this.mapMobileGrades(mobileGrades);
                if (mapped) {
                    return mapped;
                }
            }
        }
        if (!userData.cookies) {
            return undefined;
        }
        try {
            await this.ensureEamsBase();
            const dataQueryUrl = this.buildEamsUrl('/dataQuery.action');
            const data = await httpUtil.post(dataQueryUrl, {
                header: {
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0'
                },
                extraData: {
                    current: 1,
                    cxbj: '-1',
                    kcmc: null,
                    pageSize: 100,
                    pylx: '1',
                    sffx: null,
                    xn: null,
                    xq: null
                }
            });
            const dataText = data.result.toString();
            const jsonScores = this.parseScoreGroupsFromJsonText(dataText);
            if (jsonScores && jsonScores.length > 0)
                return jsonScores;
            this.logHttpSummary('Network', 'POST', dataQueryUrl, data.responseCode, dataText, 'getScores fallback to html');
            const htmlUrl = this.buildEamsUrl('/teach/grade/course/person!historyCourseGrade.action?projectType=MAJOR');
            const htmlResp = await httpUtil.get(htmlUrl, {
                header: {
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                    'Referer': this.buildEamsUrl('/home.action')
                }
            });
            const htmlText = htmlResp.result.toString();
            const htmlScores = this.parseScoreGroupsFromHtml(htmlText);
            if (htmlScores && htmlScores.length > 0)
                return htmlScores;
            this.logHttpSummary('Network', 'GET', htmlUrl, htmlResp.responseCode, htmlText, 'getScores html parse empty');
            return undefined;
        }
        catch (e) {
            austLogger.addLog('Network', 'getScores fail! ' + JSON.stringify(e));
            return undefined;
        }
    }
    private parseExamsFromHtml(rawHtml: string): ExamItem[] | undefined {
        const html = this.unwrapPossiblyJsonWrappedHtml(rawHtml);
        if (!html)
            return undefined;
        const items: ExamItem[] = [];
        let subjectIndex = -1;
        let dateIndex = -1;
        let timeIndex = -1;
        let localIndex = -1;
        let typeIndex = -1;
        let seatIndex = -1;
        const rowRe: RegExp = /<tr\b[^>]*>([\s\S]*?)<\/tr>/gi;
        let rowMatched: RegExpExecArray | null;
        while ((rowMatched = rowRe.exec(html)) !== null) {
            const rowHtml = rowMatched[1] || '';
            const cellRe: RegExp = /<t[dh]\b([^>]*)>([\s\S]*?)<\/t[dh]>/gi;
            const cells: AcademicPlanCell[] = [];
            let cellMatched: RegExpExecArray | null;
            while ((cellMatched = cellRe.exec(rowHtml)) !== null) {
                cells.push({
                    attrs: cellMatched[1] || '',
                    html: cellMatched[2] || '',
                    text: this.cleanHtmlText(cellMatched[2] || '')
                });
            }
            if (cells.length === 0)
                continue;
            const normalizedHeaders = cells.map((cell: AcademicPlanCell) => cell.text.replace(/[：:\s]/g, ''));
            const maybeSubjectIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['课程名称', '课程名']));
            const maybeDateIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['考试日期']));
            if (maybeSubjectIndex >= 0 && maybeDateIndex >= 0) {
                subjectIndex = maybeSubjectIndex;
                dateIndex = maybeDateIndex;
                timeIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['考试时间', '考试安排']));
                localIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['考试地点', '考场']));
                typeIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['考试类别', '考试性质']));
                seatIndex = normalizedHeaders.findIndex((text: string) => this.textIncludesAny(text, ['座位号', '考场座位号']));
                continue;
            }
            if (subjectIndex < 0 || dateIndex < 0)
                continue;
            const subject = this.getCellText(cells, subjectIndex);
            let date = this.getCellText(cells, dateIndex);
            if (!subject || !date || this.textIncludesAny(subject, ['课程名称', '课程名']))
                continue;
            if (date.includes('未安排'))
                date = '';
            let time = this.getCellText(cells, timeIndex);
            if (time.includes('未安排'))
                time = '';
            let local = this.getCellText(cells, localIndex);
            if (local.includes('未安排'))
                local = '';
            const seat = this.getCellText(cells, seatIndex);
            if (seat && /\d/.test(seat) && local && !local.includes('未安排')) {
                local += ` (座位号:${seat})`;
            }
            items.push({
                subject: subject,
                date: date,
                time: time,
                local: local,
                type: this.getCellText(cells, typeIndex),
                isOverdue: false
            });
        }
        return items; // Directly return the array (even if empty) to skip null-fallback
    }
    async getExams(): Promise<ExamItem[] | undefined> {
        const mobileSession = await this.ensureMobileSession();
        if (mobileSession) {
            const semesters = await this.getMobileSemesterData(mobileSession);
            const semesterId = semesters ? this.getMobileCurrentSemester(semesters)?.id : undefined;
            if (semesterId) {
                const exams = await mobileJwClient.getExamTasks(mobileSession, semesterId);
                if (mobileSession !== userData.mobileSession) {
                    return undefined;
                }
                if (Array.isArray(exams)) {
                    return this.mapMobileExams(exams);
                }
            }
        }
        if (!userData.cookies) {
            return undefined;
        }
        try {
            austLogger.addLog('Network', 'getExams start');
            await this.ensureEamsBase();
            austLogger.addLog('Network', 'getExams eamsBase=' + this.getCurrentEamsBase());
            const baseUrl = this.buildEamsUrl('/stdExamTable.action');
            const baseResp = await httpUtil.get(baseUrl, {
                header: {
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                    'Referer': this.buildEamsUrl('/home.action')
                }
            });
            const baseText = baseResp.result.toString();
            this.logHttpSummary('Network', 'GET', baseUrl, this.getResponseCode(baseResp as object), baseText, 'getExams base');
            let examBatchId = '';
            const batchMatch = /<select[^>]*name="examBatch\.id"[^>]*>[\s\S]*?<option[^>]*value="([^"]+)"/i.exec(baseText);
            if (batchMatch && batchMatch[1]) {
                examBatchId = batchMatch[1];
            }
            austLogger.addLog('Network', 'getExams examBatchId=' + (examBatchId || '<empty>'));
            let params = '';
            if (examBatchId) {
                params = `?examBatch.id=${examBatchId}`;
            }
            const htmlUrl = this.buildEamsUrl('/stdExamTable!examTable.action' + params);
            const htmlResp = await httpUtil.get(htmlUrl, {
                header: {
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                    'Referer': baseUrl
                }
            });
            const htmlText = htmlResp.result.toString();
            this.logHttpSummary('Network', 'GET', htmlUrl, this.getResponseCode(htmlResp as object), htmlText, 'getExams table');
            const items = this.parseExamsFromHtml(htmlText) || [];
            austLogger.addLog('Network', 'getExams parsed=' + items.length);
            return items;
        }
        catch (e) {
            austLogger.addLog('Network', 'getExams fail! ' + JSON.stringify(e));
            return undefined;
        }
    }
    async getExperiments(): Promise<ExperimentGroup[] | undefined> {
        try {
            await this.ensureEamsBase();
            const term = await this.getCurrentTermData();
            if (term) {
                const result: ExperimentGroup[] = [];
                let data = await httpUtil.post(this.buildEamsUrl('/dataQuery.action'), {
                    header: {
                        'Cookie': userData.cookies,
                        'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
                        'RoleCode': '01'
                    },
                    extraData: `p_xn=${term.academicYear}&p_xq=${term.semester}&p_xnxq=${term.academicYear + term.semester}&p_chaxunkkyx=&p_chaxunxqj=&p_chaxunksz=&p_chaxunjsz=&p_chaxunkc=&p_chaxunxm=&p_glctxm=0&p_glymxm=0&p_cjbj=&pageNum=1&pageSize=99`
                });
                const dataList = JSON.parse(JSON.stringify((JSON.parse(JSON.stringify((JSON.parse(data.result.toString()) as Record<string, string>).yxxm)) as Record<string, string>).list)) as Record<string, string>[];
                dataList.forEach((json) => {
                    const index = result.findIndex(i => i.name == json.kcmc);
                    const item: ExperimentItem = {
                        name: json.xmmc,
                        time: json.sksj,
                        classroom: json.dgcdmc,
                        seatNumber: json.zwh,
                        teacher: json.dgjsmc
                    };
                    if (index > -1) {
                        result[index].list.push(item);
                    }
                    else {
                        result.push({
                            name: json.kcmc,
                            list: [item]
                        });
                    }
                });
                return result;
            }
            else {
                return undefined;
            }
        }
        catch (e) {
            austLogger.addLog('Network', 'getExperiments fail! ' + JSON.stringify(e));
            return undefined;
        }
    }
}
export const network = new Network();
export class Evaluate {
    private parseCourseInfo(html: string): EvaluateItem[] {
        const result: EvaluateItem[] = [];
        const rowRegex: RegExp = /<tr\b[^>]*>([\s\S]*?)<\/tr>/g;
        let rowMatch: RegExpExecArray | null;
        while ((rowMatch = rowRegex.exec(html)) !== null) {
            const rowContent: string = rowMatch[1];
            const nameMatch: RegExpMatchArray | null = rowContent.match(/<td[^>]*class="[^"]*text-c[^"]*"[^>]*>\s*([^<]+?)\s*<\/td>/);
            if (!nameMatch || nameMatch.length < 2) {
                continue;
            }
            const courseName: string = nameMatch[1].trim();
            const cellRegex: RegExp = /<td[^>]*>([\s\S]*?)<\/td>/g;
            const cells: string[] = [];
            let cellMatch: RegExpExecArray | null;
            while ((cellMatch = cellRegex.exec(rowContent)) !== null) {
                if (cellMatch.length >= 2) {
                    cells.push(cellMatch[1]);
                }
            }
            if (cells.length < 8) {
                continue;
            }
            const course: EvaluateItem = {
                courseName: '',
                evaluateLink: '',
                evaluateCompleted: false,
                surveyLink: '',
                surveyCompleted: false
            };
            course.courseName = courseName;
            const surveyLinkMatch: RegExpMatchArray | null = cells[6].match(/<a\s[^>]*href="([^"]+)"/);
            if (surveyLinkMatch && surveyLinkMatch.length >= 2) {
                course.surveyLink = surveyLinkMatch[1];
                course.surveyCompleted = cells[6].includes("已完成");
            }
            const evaluateLinkMatch: RegExpMatchArray | null = cells[7].match(/<a\s[^>]*href="([^"]+)"/);
            if (evaluateLinkMatch && evaluateLinkMatch.length >= 2) {
                course.evaluateLink = evaluateLinkMatch[1];
                course.evaluateCompleted = cells[7].includes("已完成");
            }
            result.push(course);
        }
        return result;
    }
    private parseQueryString(query: string): Record<string, string> {
        const result: Record<string, string> = {};
        if (!query || query.trim() === '') {
            return result;
        }
        const pairs: string[] = query.split('&');
        for (let i = 0; i < pairs.length; i++) {
            const pair: string = pairs[i];
            const separatorIndex: number = pair.indexOf('=');
            let key: string;
            let value: string;
            if (separatorIndex === -1) {
                key = pair;
                value = '';
            }
            else {
                key = pair.substring(0, separatorIndex);
                value = pair.substring(separatorIndex + 1);
            }
            result[key] = value;
        }
        return result;
    }
    private generateBoundary(): string {
        const timestamp = Date.now().toString();
        const randomNum = Math.floor(Math.random() * 1000000).toString();
        return "----ArkTSBoundary" + timestamp + randomNum;
    }
    private buildFormDataBody(formData: Record<string, string>): FormDataBodyResult {
        const boundary = this.generateBoundary();
        const parts: Uint8Array[] = [];
        const crlf = buffer.from("\r\n", "utf-8");
        const keys = Object.keys(formData);
        for (let i = 0; i < keys.length; i++) {
            const key = keys[i];
            const value = formData[key];
            const boundaryLine = "--" + boundary + "\r\n";
            const boundaryBuffer = buffer.from(boundaryLine, "utf-8");
            parts.push(new Uint8Array(boundaryBuffer.buffer));
            const header = "Content-Disposition: form-data; name=\"" + key + "\"\r\n\r\n";
            const headerBuffer = buffer.from(header, "utf-8");
            parts.push(new Uint8Array(headerBuffer.buffer));
            const valueBuffer = buffer.from(value, "utf-8");
            parts.push(new Uint8Array(valueBuffer.buffer));
            parts.push(new Uint8Array(crlf.buffer));
        }
        const endBoundary = "--" + boundary + "--\r\n";
        const endBoundaryBuffer = buffer.from(endBoundary, "utf-8");
        parts.push(new Uint8Array(endBoundaryBuffer.buffer));
        let body = buffer.from("", "utf-8");
        try {
            body = buffer.concat(parts);
        }
        catch (e) {
            austLogger.addLog('Evaluate', 'buildFormDataBody fail! ' + JSON.stringify(e));
            body = buffer.from("", "utf-8");
        }
        const result: FormDataBodyResult = {
            body: body.buffer,
            contentType: "multipart/form-data; boundary=" + boundary
        };
        return result;
    }
    async getEvaluateList(): Promise<EvaluateItem[] | undefined> {
        try {
            const data = await httpUtil.get(AustEndpoints.EVALUATE_LIST, {
                header: {
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                }
            });
            return this.parseCourseInfo(data.result.toString());
        }
        catch (e) {
            austLogger.addLog('Evaluate', 'getEvaluateList fail! ' + JSON.stringify(e));
            return undefined;
        }
    }
    async evaluateAll(list: EvaluateItem[]) {
        for (let course of list) {
            let formData1 = this.buildFormDataBody(this.parseQueryString(course.evaluateLink.replace('?c=index&a=pager&', '')
                .replace('id', 'pagerId') +
                '&answer_0=1&answer_1=1&answer_2=1&answer_3=1&answer_4=1&answer_5=1&answer_6=1&answer_7=1&answer_8=1&answer_9=1&answer_10=1&answer_11=1&answer_12=1&answer_13=1&answer_14=1&answer_15=1&answer_16=1'));
            await httpUtil.post(AustEndpoints.EVALUATE_POST, {
                header: {
                    'Content-Type': formData1.contentType,
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                },
                extraData: formData1.body
            });
            let formData2 = this.buildFormDataBody(this.parseQueryString(course.surveyLink.replace('?c=index&a=pager&', '').replace('id', 'pagerId') +
                '&answer_0=1&answer_1=1&answer_2=1&answer_3=1&answer_4=1&answer_5=1&answer_6=1&answer_7=1&answer_8=1&answer_9=1&answer_10=1&answer_11=1&answer_12=1&answer_13=1&answer_14=1&answer_15=1&answer_16=1'));
            await httpUtil.post(AustEndpoints.EVALUATE_POST, {
                header: {
                    'Content-Type': formData2.contentType,
                    'Cookie': userData.cookies,
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Safari/537.36 Edg/137.0.0.0',
                },
                extraData: formData2.body
            });
        }
    }
}
export const evaluate = new Evaluate();
