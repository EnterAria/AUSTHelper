import { cachedExams, calculateTimestamps, ExamItem, network, userData } from 'core'
import { showToast } from "../util/ToolsUtil"
import { SymbolGlyphModifier } from "@kit.ArkUI"
import { calendarManager } from "@kit.CalendarKit"
import { Permissions, abilityAccessCtrl } from "@kit.AbilityKit"
import { indexPathStack } from '../util/ShareData'
import { PageDestination, pageStartOffset } from '../component/PageDestination'
import { preferencesUtil } from "preference"
import { globalContext } from "../entryability/EntryAbility"
import { listCardMod, pageBodyMod, pageEndOffset, riseIn, secondaryGlass } from '../component/LightStyles'
import { LoginPrompt } from '../component/LoginPrompt'
import { austLogger } from 'austlogger'


interface ScheduledExam {
  exam: ExamItem
  start: number
  end: number
}

function scheduleExam(exam: ExamItem): ScheduledExam {
  const times = calculateTimestamps(exam.date, exam.time)
  return { exam: exam, start: times[0], end: times[1] }
}

function hasEnded(item: ScheduledExam, now: number): boolean {
  return item.end > 0 ? item.end <= now : item.exam.isOverdue
}

function compareExams(left: ScheduledExam, right: ScheduledExam, now: number): number {
  const leftEnded = hasEnded(left, now)
  const rightEnded = hasEnded(right, now)
  if (leftEnded !== rightEnded) {
    return leftEnded ? 1 : -1
  }
  if (leftEnded) {
    return right.end - left.end
  }
  // 已排期的考试按开始时间排序，时间待定的排在已排期之后。
  return (left.start || Number.MAX_SAFE_INTEGER) - (right.start || Number.MAX_SAFE_INTEGER)
}

function examStatus(item: ScheduledExam, now: number): ResourceStr {
  if (hasEnded(item, now)) {
    return $r('app.string.exam_finished')
  }
  if (item.start <= 0) {
    return $r('app.string.exam_pending')
  }
  const diff = item.start - now
  if (diff <= 0) {
    return $r('app.string.exam_ongoing')
  }
  const minute = 60000
  const hour = 60 * minute
  const day = 24 * hour
  let label = $r('app.string.minute_later')
  let count = Math.ceil(diff / minute)
  if (diff >= day) {
    const today = new Date(now)
    const examDate = new Date(item.start)
    const first = Date.UTC(today.getFullYear(), today.getMonth(), today.getDate())
    const last = Date.UTC(examDate.getFullYear(), examDate.getMonth(), examDate.getDate())
    count = (last - first) / day
    label = $r('app.string.day_later')
  } else if (diff >= hour) {
    count = Math.floor(diff / hour)
    label = $r('app.string.hour_later')
  }
  return globalContext.resourceManager.getStringSync(label.id).replace('%s', count.toString())
}

@Builder
export function examPageBuilder() {
  ExamPage()
}

@ComponentV2
struct ExamPage {
  @Local isLoading: boolean = false
  @Local isFail: boolean = false
  @Local needsLogin: boolean = false
  @Local syncingCalendar: boolean = false
  @Local schedule: ScheduledExam[] = []
  @Local now: number = Date.now()
  private timer: number = -1
  private active: boolean = false

  private getExamReminderTimes(): number[] {
    return [1440, 60, 15, 5]
  }

  private buildExamCalendarAccount(): calendarManager.CalendarAccount {
    return {
      name: 'austHelperExam',
      type: calendarManager.CalendarType.LOCAL,
      displayName: `${globalContext.resourceManager.getStringSync($r('app.string.EntryAbility_label').id)} - ` +
        `${globalContext.resourceManager.getStringSync($r('app.string.exam_schedule').id)}`
    }
  }

  private buildExamCalendarEvents(): calendarManager.Event[] {
    const events: calendarManager.Event[] = []
    const now = Date.now()
    const prefix = globalContext.resourceManager.getStringSync($r('app.string.exam').id)
    for (const item of this.schedule) {
      if (item.start <= now || item.end <= item.start) {
        continue
      }
      const event: calendarManager.Event = {
        type: calendarManager.EventType.IMPORTANT,
        startTime: item.start,
        endTime: item.end,
        title: `[${prefix}] ${item.exam.subject}`,
        location: { location: item.exam.local },
        description: item.exam.type,
        reminderTime: this.getExamReminderTimes()
      }
      if (!events.some((existing: calendarManager.Event) => this.isSameExamCalendarEvent(existing, event))) {
        events.push(event)
      }
    }
    return events
  }

  private isSameReminderTimes(left?: number[], right?: number[]): boolean {
    const leftList = (left || []).slice().sort((a: number, b: number) => a - b)
    const rightList = (right || []).slice().sort((a: number, b: number) => a - b)
    return leftList.length === rightList.length && leftList.every((value: number, i: number) => value === rightList[i])
  }

  private isSameExamCalendarEvent(left: calendarManager.Event, right: calendarManager.Event): boolean {
    return left.startTime === right.startTime &&
      left.endTime === right.endTime &&
      (left.title || '') === (right.title || '')
  }

  private shouldUpdateExamCalendarEvent(current: calendarManager.Event, target: calendarManager.Event): boolean {
    const currentLocation = current.location && current.location.location ? current.location.location : ''
    const targetLocation = target.location && target.location.location ? target.location.location : ''
    return currentLocation !== targetLocation ||
      current.type !== target.type ||
      (current.description || '') !== (target.description || '') ||
      !this.isSameReminderTimes(current.reminderTime, target.reminderTime)
  }

  private mergeExamCalendarEvent(current: calendarManager.Event, target: calendarManager.Event): calendarManager.Event {
    return {
      id: current.id,
      type: target.type,
      title: target.title,
      location: target.location,
      startTime: target.startTime,
      endTime: target.endTime,
      isAllDay: current.isAllDay,
      timeZone: current.timeZone,
      reminderTime: target.reminderTime,
      recurrenceRule: current.recurrenceRule,
      description: target.description,
      service: current.service,
      identifier: current.identifier,
      isLunar: current.isLunar
    }
  }

  private async ensureExamCalendar(calendarMgr: calendarManager.CalendarManager): Promise<calendarManager.Calendar> {
    const account = this.buildExamCalendarAccount()
    const calendars = await calendarMgr.getAllCalendars()
    for (const calendar of calendars) {
      const info = calendar.getAccount()
      if (info.name === account.name && info.type === account.type) {
        return calendar
      }
    }
    return await calendarMgr.createCalendar(account)
  }

  private async enableExamCalendarReminder(calendar: calendarManager.Calendar): Promise<void> {
    const currentConfig = calendar.getConfig()
    const nextConfig: calendarManager.CalendarConfig = {
      enableReminder: true
    }
    if (currentConfig.color) {
      nextConfig.color = currentConfig.color
    }
    await calendar.setConfig(nextConfig)
  }

  private async syncCalendar(): Promise<void> {
    if (this.syncingCalendar || this.isLoading) {
      return
    }
    const targetEvents = this.buildExamCalendarEvents()
    if (targetEvents.length === 0) {
      showToast($r('app.string.no_schedule_needs_to_be_added'))
      return
    }
    this.syncingCalendar = true
    try {
      const permissions: Permissions[] = ['ohos.permission.READ_CALENDAR', 'ohos.permission.WRITE_CALENDAR']
      const context = globalContext
      const result = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(context, permissions)
      if (result.authResults.length !== permissions.length || result.authResults.some((value: number) => value !== 0)) {
        showToast($r('app.string.permission_denied'))
        return
      }
      const calendar = await this.ensureExamCalendar(calendarManager.getCalendarManager(context))
      await this.enableExamCalendarReminder(calendar)
      const existingEvents = await calendar.getEvents()
      const eventsToAdd: calendarManager.Event[] = []
      let updated = 0
      for (const target of targetEvents) {
        const existing = existingEvents.find((event: calendarManager.Event) => this.isSameExamCalendarEvent(event, target))
        if (!existing) {
          eventsToAdd.push(target)
        } else if (this.shouldUpdateExamCalendarEvent(existing, target)) {
          await calendar.updateEvent(this.mergeExamCalendarEvent(existing, target))
          updated++
        }
      }
      if (eventsToAdd.length > 0) {
        await calendar.addEvents(eventsToAdd)
      }
      showToast(eventsToAdd.length + updated > 0 ? $r('app.string.added_to_calendar') :
        $r('app.string.no_schedule_needs_to_be_added'))
    } catch {
      austLogger.addLog('ExamPage', 'Calendar sync failed', true)
      showToast($r('app.string.add_failed'))
    } finally {
      this.syncingCalendar = false
    }
  }

  private async getExamDataWithTimeout(timeoutMs: number): Promise<ExamItem[] | undefined> {
    let timer = -1
    const timeout = new Promise<ExamItem[] | undefined>((resolve) => {
      timer = setTimeout(() => resolve(undefined), timeoutMs)
    })
    try {
      return await Promise.race([network.getExams(), timeout])
    } finally {
      clearTimeout(timer)
    }
  }

  aboutToAppear(): void {
    this.active = true
    const cached = cachedExams()
    if (cached.length > 0) {
      this.setSchedule(cached)
    }
    this.getData()
  }

  aboutToDisappear(): void {
    this.active = false
    this.stopClock()
  }

  private setSchedule(exams: ExamItem[]): void {
    this.now = Date.now()
    this.schedule = exams.map(scheduleExam).sort((a: ScheduledExam, b: ScheduledExam) => compareExams(a, b, this.now))
  }

  private updateClock(): void {
    this.stopClock()
    const previous = this.now
    this.now = Date.now()
    if (this.schedule.some((item: ScheduledExam) => hasEnded(item, this.now) !== hasEnded(item, previous))) {
      this.schedule = this.schedule.slice().sort((a: ScheduledExam, b: ScheduledExam) => compareExams(a, b, this.now))
    }
    let delay = 60000 - this.now % 60000
    for (const item of this.schedule) {
      const next = item.start > this.now ? item.start : item.end
      if (next > this.now) {
        delay = Math.min(delay, next - this.now)
      }
    }
    this.timer = setTimeout(() => this.updateClock(), delay)
  }

  private stopClock(): void {
    clearTimeout(this.timer)
    this.timer = -1
  }

  private async getData(): Promise<void> {
    if (this.isLoading || this.syncingCalendar) {
      return
    }
    this.isLoading = true
    this.isFail = false
    this.needsLogin = false
    try {
      if (!network.hasLoggedIn() && !(await network.restoreLoginState())) {
        this.needsLogin = true
        return
      }
      const owner = userData.mobileSession.userCode
      const data = await this.getExamDataWithTimeout(20000)
      if (!this.active) {
        return
      }
      if (owner !== userData.mobileSession.userCode || !network.hasLoggedIn()) {
        this.needsLogin = !network.hasLoggedIn()
        this.isFail = !this.needsLogin
        this.schedule = []
        return
      }
      if (!data) {
        this.isFail = true
        return
      }
      this.setSchedule(data)
      preferencesUtil.putPreferencesValue('aust', 'examList', this.schedule.map((item: ScheduledExam) => item.exam))
      userData.examRevision++
    } catch {
      this.isFail = true
    } finally {
      this.isLoading = false
    }
  }

  @Builder
  examCard(item: ScheduledExam) {
    Column({ space: 8 }) {
      Row({ space: 12 }) {
        Text(item.exam.subject)
          .fontWeight(FontWeight.Medium)
          .fontSize(18)
          .layoutWeight(1)
        Text(examStatus(item, this.now))
          .fontWeight(FontWeight.Medium)
          .fontSize(15)
          .fontColor(hasEnded(item, this.now) ? $r('app.color.text_color') : $r('app.color.main_color'))
          .textAlign(TextAlign.End)
          .constraintSize({ maxWidth: '40%' })
      }.width('100%')
      if (item.exam.date || item.exam.time) {
        Text(`${item.exam.date || ''} ${item.exam.time || ''}`.trim()).fontSize(16)
      }
      if (item.exam.local) {
        Text(item.exam.local).fontSize(16).opacity(0.85)
      }
      if (item.exam.type) {
        Text(item.exam.type).fontSize(13).opacity(0.75)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(16)
    .opacity(hasEnded(item, this.now) ? 0.82 : 1)
  }

  build() {
    PageDestination({
      title: $r('app.string.exam_schedule'),
      onShown: () => {
        this.updateClock()
        if (this.needsLogin && network.hasLoggedIn()) {
          this.getData()
        }
      },
      onHidden: () => this.stopClock(),
      menus: this.needsLogin && this.schedule.length === 0 ? [] : [
        {
          value: $r('app.string.refresh'),
          symbolIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_clockwise')),
          action: () => {
            this.getData()
          },
          isEnabled: !this.isLoading && !this.syncingCalendar
        },
        {
          value: $r('app.string.add_to_calendar'),
          symbolIcon: new SymbolGlyphModifier($r('sys.symbol.calendar_badge_plus')),
          action: () => {
            this.syncCalendar()
          },
          isEnabled: this.schedule.length > 0 && !this.isLoading && !this.syncingCalendar
        }
      ]
    }) {
      Column({ space: 12 }) {
        if (this.isLoading) {
          LoadingProgress().width(this.schedule.length > 0 ? 24 : 48).aspectRatio(1)
        } else if (this.needsLogin) {
          LoginPrompt({
            icon: $r('sys.symbol.calendar_badge_clock'),
            message: $r('app.string.exam_sign_in'),
            onLogin: () => indexPathStack.pushPathByName('loginPage', undefined)
          })
        } else if (this.isFail) {
          Row({ space: 12 }) {
            Text(this.schedule.length > 0 ? $r('app.string.exam_cached') : $r('app.string.acquisition_failed'))
              .fontSize(15)
              .layoutWeight(1)
            Button($r('app.string.retry'))
              .attributeModifier(secondaryGlass)
              .onClick(() => this.getData())
          }.padding(12).attributeModifier(listCardMod)
        } else if (this.schedule.length === 0) {
          Text($r('app.string.not_exam')).fontSize(18).opacity(0.75)
        }
        if (this.schedule.length > 0) {
          List({ space: 10 }) {
            ForEach(this.schedule, (item: ScheduledExam) => {
              ListItem() {
                this.examCard(item)
              }.attributeModifier(listCardMod)
            }, (item: ScheduledExam, index: number) => `${index}:${JSON.stringify(item.exam)}`)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Auto)
          .contentEndOffset(pageEndOffset())
          .contentStartOffset(this.isLoading || this.isFail ? 0 : pageStartOffset())
          .transition(riseIn())
        }
      }
      .width('100%')
      .attributeModifier(pageBodyMod)
      .justifyContent(FlexAlign.Center)
      .padding({ left: 16, right: 16, top: this.schedule.length > 0 && (this.isLoading || this.isFail) ? pageStartOffset() : 0 })
    }
  }
}
