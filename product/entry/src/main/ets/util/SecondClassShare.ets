import { ScActivityDetail, ScActivityItem } from 'core'

// 每次打开详情都持有独立的路由参数，只有报名状态变化后才刷新活动列表。
export class ScActivityRoute {
  readonly id: string
  readonly onChanged: () => void

  constructor(id: string, onChanged: () => void) {
    this.id = id
    this.onChanged = onChanged
  }
}

export function formatScHours(value: number): string {
  if (!Number.isFinite(value) || value <= 0) {
    return '0'
  }
  return value.toFixed(2).replace(/\.00$/, '').replace(/(\.\d)0$/, '$1')
}

export function scStatusLabel(status: number): ResourceStr {
  switch (status) {
    case 4:
      return $r('app.string.second_class_status_wait_enroll')
    case 5:
      return $r('app.string.second_class_status_enrolling')
    case 6:
      return $r('app.string.second_class_status_wait_start')
    case 7:
      return $r('app.string.second_class_status_running')
    default:
      return status > 7 ? $r('app.string.second_class_status_finished') : ''
  }
}

export function scEnrolled(activity: ScActivityItem | ScActivityDetail): boolean {
  return activity.applyStatus === 2 || activity.applyStatus === 3
}

export function scEnrollmentLabel(activity: ScActivityItem | ScActivityDetail): ResourceStr {
  return activity.applyStatus === 2 ? $r('app.string.second_class_pending') : $r('app.string.second_class_enrolled')
}

function padded(value: number): string {
  return value.toString().padStart(2, '0')
}

function dateText(date: Date, year: boolean): string {
  return (year ? date.getFullYear() + '.' : '') + padded(date.getMonth() + 1) + '.' + padded(date.getDate())
}

function timeText(date: Date): string {
  return padded(date.getHours()) + ':' + padded(date.getMinutes())
}

export function scTimeRange(start: number, end: number, detailed: boolean = false): string {
  const first = new Date(start)
  const last = new Date(end)
  const hasStart = start > 0 && Number.isFinite(first.getTime())
  const hasEnd = end > 0 && Number.isFinite(last.getTime())
  if (!hasStart && !hasEnd) {
    return ''
  }
  const from = hasStart ? first : last
  const sameDay = from.toDateString() === last.toDateString()
  const includeYear = detailed || from.getFullYear() !== new Date().getFullYear()
  let result = dateText(from, includeYear)
  if (detailed || sameDay || !hasEnd) {
    result += ' ' + timeText(from)
  }
  if (!hasStart || !hasEnd || start === end) {
    return result
  }
  if (sameDay) {
    return result + ' – ' + timeText(last)
  }
  return result + ' – ' + dateText(last, first.getFullYear() !== last.getFullYear()) +
    (detailed ? ' ' + timeText(last) : '')
}
