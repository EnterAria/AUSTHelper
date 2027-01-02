import { ScActivityDetail, ScActivityItem } from 'core'
import { globalContext } from '../entryability/EntryAbility'
import { showToast } from './ToolsUtil'

export async function openScFile(url: string): Promise<void> {
  if (!/^https:\/\/[a-z0-9.-]+(\/|$)/i.test(url)) {
    showToast($r('app.string.sc_work_open_error'))
    return
  }
  try {
    await globalContext.openLink(url)
  } catch {
    showToast($r('app.string.sc_work_open_error'))
  }
}

export class ScWorkRoute {
  readonly detail: ScActivityDetail
  readonly onSubmitted: () => void

  constructor(detail: ScActivityDetail, onSubmitted: () => void) {
    this.detail = detail
    this.onSubmitted = onSubmitted
  }
}

// 报名状态或作业变化后刷新关联列表。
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
  return activity.applyStatus === 2 && activity.cancelStatus !== 2
}

export function scEnrollmentLabel(activity: ScActivityItem | ScActivityDetail): ResourceStr {
  if (activity.cancelStatus === 1) {
    return $r('app.string.sc_cancel_pending')
  }
  if (activity.cancelStatus === 2) {
    return $r('app.string.sc_cancelled_label')
  }
  if (activity.cancelStatus === 3) {
    return $r('app.string.sc_cancel_denied')
  }
  if (activity.applyStatus === 3) {
    return $r('app.string.sc_enroll_rejected')
  }
  if (activity.applyStatus === 1) {
    return $r('app.string.second_class_pending')
  }
  return scEnrolled(activity) ? $r('app.string.second_class_enrolled') : ''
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
