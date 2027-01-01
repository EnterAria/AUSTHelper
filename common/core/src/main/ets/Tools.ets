import { preferencesUtil } from 'preference';
import { ExamItem, LessonData, LessonItem, LessonItemCard, LessonTimeItem, ScheduleSnapshot, WeeksAndClassroom } from './Interfaces';

const LESSON_STORE = 'aust_lesson';
const SNAPSHOT_KEY = 'scheduleSnapshot';
const MAX_WEEKS = 53;
const MAX_UNITS = 24;

export function dateToMilliseconds(dateStr: string): number {
  const parts = dateStr.split('-');
  const year = parseInt(parts[0]);
  const month = parseInt(parts[1]) - 1;
  const day = parseInt(parts[2]);
  const date = new Date(year, month, day);
  return date.getTime();
}

export function parseClassroomSchedule(text: string): WeeksAndClassroom {
  const match = text.split('][');

  if (!match || match.length != 2) {
    return {
      classroom: '',
      weeks: []
    }
  }
  const weekPart = match[0].replace('[', '');
  const location = match[1].replace(']', '');
  const weeks: number[] = [];
  const cleanedWeekPart = weekPart.replace(/[^\d,-]/g, '')
  const ranges = cleanedWeekPart.split(",");
  for (const range of ranges) {
    if (range.includes("-")) {
      const rangeParts = range.split("-");
      const startStr = rangeParts[0];
      const endStr = rangeParts[1];

      const start = parseInt(startStr);
      const end = parseInt(endStr);

      if (!isNaN(start) && !isNaN(end)) {
        for (let week = start; week <= end; week++) {
          weeks.push(week);
        }
      }
    } else {
      const week = parseInt(range);
      if (!isNaN(week)) {
        weeks.push(week);
      }
    }
  }
  const uniqueWeeks = Array.from(new Set(weeks));
  const sortedWeeks = uniqueWeeks.sort((a, b) => a - b);

  return {
    classroom: location,
    weeks: sortedWeeks
  };
}

function parseTime(value: string): number {
  if (typeof value !== 'string') {
    return -1;
  }
  const match = /^([01]?\d|2[0-3]):([0-5]\d)(?::([0-5]\d))?$/.exec((value || '').trim());
  if (!match) {
    return -1;
  }
  return (Number(match[1]) * 3600 + Number(match[2]) * 60 + Number(match[3] || 0)) * 1000;
}

export function calculateTimestamps(dateStr: string, timeRangeStr: string): number[] {
  if (typeof dateStr !== 'string' || typeof timeRangeStr !== 'string') {
    return [0, 0];
  }
  const date = /^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$/.exec((dateStr || '').trim());
  const times = (timeRangeStr || '').replace(/：/g, ':').split(/[-~～—–－至]/);
  if (!date || times.length !== 2) {
    return [0, 0];
  }
  const year = Number(date[1]);
  const month = Number(date[2]) - 1;
  const day = Number(date[3]);
  const start = parseTime(times[0]);
  const end = parseTime(times[1]);
  const midnight = new Date(year, month, day);
  if (start < 0 || end < 0 || start === end || midnight.getFullYear() !== year ||
    midnight.getMonth() !== month || midnight.getDate() !== day) {
    return [0, 0];
  }
  const from = new Date(year, month, day, 0, 0, 0, start);
  const to = new Date(year, month, day + (end < start ? 1 : 0), 0, 0, 0, end);
  return [from.getTime(), to.getTime()];
}

function validExam(exam: ExamItem): boolean {
  return !!exam && typeof exam.subject === 'string' && exam.subject.trim().length > 0 &&
    typeof exam.date === 'string' && typeof exam.time === 'string' &&
    (exam.local === undefined || typeof exam.local === 'string') &&
    (exam.type === undefined || typeof exam.type === 'string') &&
    (exam.isOverdue === undefined || typeof exam.isOverdue === 'boolean');
}

export function cachedExams(): ExamItem[] {
  const exams = preferencesUtil.getPreferencesValue('aust', 'examList', []) as ExamItem[];
  if (!Array.isArray(exams)) {
    return [];
  }
  return exams.filter(validExam).map((item: ExamItem): ExamItem => {
    return {
      subject: item.subject,
      date: item.date,
      time: item.time,
      local: item.local || '',
      type: item.type || '',
      isOverdue: item.isOverdue === true
    };
  });
}

export function upcomingExams(exams: ExamItem[], now: number): ExamItem[] {
  const starts = new Map<ExamItem, number>();
  const result: ExamItem[] = [];
  if (!Array.isArray(exams)) {
    return result;
  }
  for (const exam of exams) {
    if (!validExam(exam)) {
      continue;
    }
    const range = calculateTimestamps(exam.date, exam.time);
    if (range[1] > now) {
      starts.set(exam, range[0]);
      result.push(exam);
    }
  }
  return result.sort((a: ExamItem, b: ExamItem) => (starts.get(a) || 0) - (starts.get(b) || 0));
}

export function getExamListCard(context: Context): ExamItem[] {
  preferencesUtil.init(context);
  preferencesUtil.reloadPreferences('aust');
  return upcomingExams(cachedExams(), Date.now());
}

function validLesson(item: LessonItem, weekCount: number): boolean {
  return !!item && typeof item.name === 'string' && item.name.trim().length > 0 &&
    typeof item.teacher === 'string' && typeof item.classroom === 'string' &&
    (item.ignore === undefined || typeof item.ignore === 'boolean') &&
    Array.isArray(item.week) && item.week.length > 0 && item.week.every((week: number) =>
      Number.isInteger(week) && week > 0 && week <= weekCount) &&
    Number.isInteger(item.weekday) && item.weekday >= 0 && item.weekday < 7 &&
    Number.isInteger(item.startClass) && Number.isInteger(item.endClass) &&
    item.startClass >= 0 && item.startClass <= item.endClass && item.endClass < MAX_UNITS;
}

export function validLessonData(data: LessonData): boolean {
  if (!data || !Number.isFinite(data.firstDay) || data.firstDay <= 0 ||
    !Number.isFinite(new Date(data.firstDay).getTime()) || !Array.isArray(data.lessons) ||
    !Array.isArray(data.timeTable) || data.timeTable.length === 0 || data.timeTable.length > MAX_UNITS) {
    return false;
  }
  const count = data.weekCount === undefined ? MAX_WEEKS : data.weekCount;
  if (!Number.isInteger(count) || count < 1 || count > MAX_WEEKS) {
    return false;
  }
  let hasTime = false;
  for (const slot of data.timeTable) {
    if (!slot) {
      return false;
    }
    if (slot.start === '--' && slot.end === '--') {
      continue;
    }
    const start = parseTime(slot.start);
    if (start < 0 || parseTime(slot.end) <= start) {
      return false;
    }
    hasTime = true;
  }
  return hasTime && data.lessons.every((item: LessonItem) => validLesson(item, count));
}

function formatLessonTime(value: string): string {
  const time = parseTime(value);
  if (time < 0) {
    return '--';
  }
  const minutes = Math.floor(time / 60000);
  const seconds = time / 1000 % 60;
  const text = Math.floor(minutes / 60).toString().padStart(2, '0') + ':' + (minutes % 60).toString().padStart(2, '0');
  return seconds ? text + ':' + seconds.toString().padStart(2, '0') : text;
}

// 按原节次保留缺失的作息行，避免后续课程整体提前。
export function lessonTimeTable(data: LessonData): LessonTimeItem[] {
  const table: LessonTimeItem[] = [];
  const padTo = (count: number): void => {
    while (table.length < count && table.length < MAX_UNITS) {
      table.push({ index: (table.length + 1).toString(), subIndex: '', name: '', start: '--', end: '--' });
    }
  };
  for (const item of data.timeTable) {
    const unit = Number(item.index);
    const index = Number.isInteger(unit) && unit > 0 && unit <= MAX_UNITS ? unit - 1 : table.length;
    if (index >= MAX_UNITS) {
      continue;
    }
    padTo(index);
    table[index] = {
      index: (index + 1).toString(),
      subIndex: item.subIndex || '',
      name: item.name || '',
      start: formatLessonTime(item.start),
      end: formatLessonTime(item.end)
    };
  }
  for (const item of data.lessons) {
    padTo(item.endClass + 1);
  }
  return table;
}

function scheduleOwner(): string {
  const account = preferencesUtil.getPreferencesValue('aust', 'account', '') as string;
  return typeof account === 'string' ? account.trim() : '';
}

function legacySchedule(owner: string): ScheduleSnapshot {
  const snapshot: ScheduleSnapshot = { owner: owner, semesterId: '', lastSync: 0 };
  if (preferencesUtil.getPreferencesValue(LESSON_STORE, 'lessonDataVersion', 0) !== 2) {
    return snapshot;
  }
  // getSync 的默认值必须与存储类型一致，缺失的数组需要与已同步的空课表区分。
  const missingLessons: LessonItem[] = [{
    name: '', teacher: '', classroom: '', week: [], weekday: 0, startClass: 0, endClass: 0, ignore: false
  }];
  snapshot.schedule = {
    firstDay: preferencesUtil.getPreferencesValue(LESSON_STORE, 'termStart', 0) as number,
    lessons: preferencesUtil.getPreferencesValue(LESSON_STORE, 'lessonList', missingLessons) as LessonItem[],
    timeTable: preferencesUtil.getPreferencesValue(LESSON_STORE, 'timeTable', []) as LessonTimeItem[]
  };
  snapshot.lastSync = preferencesUtil.getPreferencesValue(LESSON_STORE, 'lastSync', 0) as number;
  snapshot.semesterId = preferencesUtil.getPreferencesValue(LESSON_STORE, 'semesterId', '') as string;
  return snapshot;
}

function validTodaySchedule(schedule: LessonData, now: Date): boolean {
  if (!validLessonData(schedule)) {
    return false;
  }
  const weekday = (now.getDay() + 6) % 7;
  const week = weekNumber(schedule.firstDay, now);
  return schedule.lessons.every((item: LessonItem) => item.weekday === weekday && item.week.includes(week));
}

export function readScheduleSnapshot(): ScheduleSnapshot {
  const owner = scheduleOwner();
  const missing: ScheduleSnapshot = { owner: '', semesterId: '', lastSync: -1 };
  const value = preferencesUtil.getPreferencesValue(LESSON_STORE, SNAPSHOT_KEY, missing) as ScheduleSnapshot;
  const saved = value && value.lastSync === -1 && value.owner === '' ? legacySchedule(owner) : value;
  const snapshot: ScheduleSnapshot = { owner: owner, semesterId: '', lastSync: 0 };
  if (!saved || saved.owner !== owner) {
    return snapshot;
  }
  if (saved.schedule && validLessonData(saved.schedule)) {
    snapshot.schedule = saved.schedule;
    snapshot.schedule.timeTable = lessonTimeTable(saved.schedule);
    snapshot.semesterId = typeof saved.semesterId === 'string' ? saved.semesterId : '';
    snapshot.lastSync = Number.isFinite(saved.lastSync) ? saved.lastSync : 0;
  }
  const now = new Date();
  if (saved.today && saved.todayAt && Number.isFinite(saved.todayAt) &&
    new Date(saved.todayAt).toDateString() === now.toDateString() && validTodaySchedule(saved.today, now)) {
    snapshot.today = saved.today;
    snapshot.today.timeTable = lessonTimeTable(saved.today);
    snapshot.todayAt = saved.todayAt;
  }
  return snapshot;
}

export function cachedSchedule(): LessonData | undefined {
  return readScheduleSnapshot().schedule;
}

export function cachedTodaySchedule(): LessonData | undefined {
  const snapshot = readScheduleSnapshot();
  return snapshot.today || snapshot.schedule;
}

export function saveScheduleSnapshot(snapshot: ScheduleSnapshot): void {
  if (snapshot.owner !== scheduleOwner() || !snapshot.schedule || !validLessonData(snapshot.schedule)) {
    return;
  }
  // 全量刷新或忽略状态改变时，一次写入同时淘汰当日快照。
  const next: ScheduleSnapshot = {
    owner: snapshot.owner,
    semesterId: snapshot.semesterId,
    lastSync: snapshot.lastSync,
    schedule: snapshot.schedule
  };
  preferencesUtil.putPreferencesValue(LESSON_STORE, SNAPSHOT_KEY, next);
}

export function saveTodaySchedule(schedule: LessonData): void {
  const now = new Date();
  if (!validTodaySchedule(schedule, now)) {
    return;
  }
  const snapshot = readScheduleSnapshot();
  if (!snapshot.owner) {
    return;
  }
  snapshot.today = schedule;
  snapshot.todayAt = now.getTime();
  preferencesUtil.putPreferencesValue(LESSON_STORE, SNAPSHOT_KEY, snapshot);
}

export function weekNumber(firstDay: number, now: Date): number {
  const first = new Date(firstDay);
  const start = Date.UTC(first.getFullYear(), first.getMonth(), first.getDate());
  const today = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate());
  return Math.floor((today - start) / 604800000) + 1;
}

export function remainingClasses(schedule: LessonData, now: Date): LessonItemCard[] {
  const list: LessonItemCard[] = [];
  if (!schedule || !Array.isArray(schedule.lessons) || !Array.isArray(schedule.timeTable)) {
    return list;
  }
  const week = weekNumber(schedule.firstDay, now);
  if (week < 1 || week > (schedule.weekCount || MAX_WEEKS)) {
    return list;
  }
  const weekday = (now.getDay() + 6) % 7;
  const time = ((now.getHours() * 60 + now.getMinutes()) * 60 + now.getSeconds()) * 1000;
  for (const lesson of schedule.lessons) {
    if (!lesson || lesson.ignore || lesson.weekday !== weekday || !validLesson(lesson, MAX_WEEKS) ||
      !lesson.week.includes(week)) {
      continue;
    }
    const from = schedule.timeTable[lesson.startClass];
    const to = schedule.timeTable[lesson.endClass];
    if (!from || !to) {
      continue;
    }
    const start = parseTime(from.start);
    const end = parseTime(to.end);
    if (start < 0 || end <= start || end <= time) {
      continue;
    }
    list.push({
      name: lesson.name,
      classroom: lesson.classroom,
      startTime: from.start,
      endTime: to.end
    });
  }
  return list.sort((a: LessonItemCard, b: LessonItemCard) => parseTime(a.startTime) - parseTime(b.startTime));
}

export function getTodayClassCard(context: Context): LessonItemCard[] {
  preferencesUtil.init(context);
  preferencesUtil.reloadPreferences('aust');
  preferencesUtil.reloadPreferences('aust_lesson');
  const schedule = cachedTodaySchedule();
  return schedule ? remainingClasses(schedule, new Date()) : [];
}

export function HHMMToMilliseconds(timeStr: string): number {
  const time = parseTime(timeStr);
  if (time < 0) {
    throw new Error('Invalid time');
  }
  return time;
}

export function MillisecondsToDate(timestamp: number): string {
  const date = new Date(timestamp);

  // 获取年月日
  const month = date.getMonth() + 1; // 月份从0开始，需要+1
  const day = date.getDate();

  // 格式化为两位数
  const padZero = (num: number): string => num.toString().padStart(2, '0');

  return `${padZero(month)}/${padZero(day)}`;
}
