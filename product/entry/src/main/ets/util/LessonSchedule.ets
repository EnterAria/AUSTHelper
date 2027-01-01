import { LessonData, LessonItem, LessonWeek } from 'core'
export { lessonTimeTable, validLessonData } from 'core'

export function lessonDate(firstDay: number, dayOffset: number): number {
  const date = new Date(firstDay)
  date.setDate(date.getDate() + dayOffset)
  return date.getTime()
}

export function lessonWeeks(data: LessonData): LessonWeek[] {
  let count = data.weekCount || 20
  for (const lesson of data.lessons) {
    for (const week of lesson.week) {
      count = Math.max(count, week)
    }
  }
  const weeks: LessonWeek[] = []
  for (let i = 0; i < count; i++) {
    weeks.push({ week: i + 1, startDate: lessonDate(data.firstDay, i * 7) })
  }
  return weeks
}

export function lessonKey(item: LessonItem): string {
  return [item.name, item.teacher, item.classroom, item.weekday.toString(),
    item.startClass.toString(), item.endClass.toString()].join('|')
}

export function keepIgnoredLessons(previous: LessonItem[], next: LessonItem[]): void {
  const ignored = new Set<string>()
  for (const item of previous) {
    if (item.ignore) {
      ignored.add(lessonKey(item))
    }
  }
  for (const item of next) {
    if (ignored.has(lessonKey(item))) {
      item.ignore = true
    }
  }
}
