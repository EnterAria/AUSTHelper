import {
  HHMMToMilliseconds, LessonData, LessonTimeItem, LessonWeek, LessonItem, MillisecondsToDate,
  network, readScheduleSnapshot, saveScheduleSnapshot, ScheduleSnapshot, userData, UserData, weekNumber
} from 'core'
import { showToast } from '../util/ToolsUtil'
import { SymbolGlyphModifier } from '@kit.ArkUI'
import { Permissions, abilityAccessCtrl } from '@kit.AbilityKit'
import { calendarManager } from '@kit.CalendarKit'
import { unifiedDataChannel } from '@kit.ArkData'
import { LazyForEachList } from '../util/LazyForEachUtil'
import {
  keepIgnoredLessons, lessonDate, lessonKey, lessonTimeTable, lessonWeeks, validLessonData
} from '../util/LessonSchedule'
import { globalContext } from '../entryability/EntryAbility'
import { floatingMaterial, pageBodyMod, pageEndOffset, riseIn, secondaryGlass } from '../component/LightStyles'
import { PageDestination, pageStartOffset } from '../component/PageDestination'
import { TAB_CLEARANCE } from '../component/CampusLayout'
import { LoginPrompt } from '../component/LoginPrompt'
import { indexPathStack } from '../util/ShareData'
import { austLogger } from 'austlogger'

const LESSON_ROW_HEIGHT = 68
const WEEK_HEADER_HEIGHT = 52
const WEEK_CONTROLS_HEIGHT = 50
const WEEK_BUTTON_SIZE = 44
const TIME_COLUMN_WIDTH = 38
const GRID_SIDE_INSET = 8
const REFRESH_INTERVAL = 24 * 60 * 60 * 1000

function calendarKey(event: calendarManager.Event): string {
  return `${event.startTime}|${event.endTime}|${event.title || ''}`
}

@Builder
export function lessonPageBuilder() {
  LessonPage()
}

@ComponentV2
export struct LessonPage {
  @Param embedded: boolean = false
  @Param active: boolean = true
  @Local private listMode: boolean = false
  @Local data: UserData = userData
  @Local isLoading: boolean = false
  @Local hasSchedule: boolean = false
  @Local currentWeek: number = 1
  @Local currentWeekday: number = 0
  @Local timeTable: LessonTimeItem[] = []
  @Local lazyTables: LazyForEachList<LessonWeek> = new LazyForEachList<LessonWeek>([])
  @Local rowsTemplateString: string = ''
  @Local lessonList: LessonItem[] = []
  @Local currentPage: number = 0
  private termStart: number = 0
  private snapshot: ScheduleSnapshot = readScheduleSnapshot()
  private controller: SwiperController = new SwiperController()
  private weekdays: string[] = globalContext.resourceManager.getStringSync($r('app.string.weekday_string').id).split('/')
  private requestId: number = 0

  aboutToAppear(): void {
    const ui = this.getUIContext()
    this.listMode = ui.fp2px(1) > ui.vp2px(1) * 1.25
    if (this.snapshot.schedule) {
      this.applySchedule(this.snapshot.schedule)
    }
    this.refreshWhenVisible()
  }

  @Monitor('active')
  private refreshWhenVisible(): void {
    if (!this.active) {
      return
    }
    if (this.hasSchedule) {
      this.updateToday()
    }
    const currentSemester = this.data.mobileSession.currentSemesterId || ''
    const changedSemester = currentSemester.length > 0 && this.snapshot.semesterId !== currentSemester
    const age = Date.now() - this.snapshot.lastSync
    if (!this.hasSchedule || (this.data.mobileLoggedIn && (changedSemester || age < 0 || age >= REFRESH_INTERVAL))) {
      this.getData()
    }
  }

  aboutToDisappear(): void {
    this.requestId++
  }

  private updateToday(): void {
    const now = new Date()
    this.currentWeekday = (now.getDay() + 6) % 7
    this.currentWeek = weekNumber(this.termStart, now)
  }

  private applySchedule(schedule: LessonData): void {
    const sameTerm = this.termStart === schedule.firstDay
    if (sameTerm) {
      keepIgnoredLessons(this.lessonList, schedule.lessons)
    }
    this.termStart = schedule.firstDay
    this.updateToday()
    this.timeTable = lessonTimeTable(schedule)
    schedule.timeTable = this.timeTable
    this.snapshot.schedule = schedule
    this.rowsTemplateString = this.timeTable.map((): string => '1fr').join(' ')
    this.lessonList = schedule.lessons
    const weeks = lessonWeeks(schedule)
    if (!sameTerm || this.lazyTables.totalCount() !== weeks.length) {
      this.lazyTables = new LazyForEachList<LessonWeek>(weeks)
    }
    const targetPage = sameTerm ? this.currentPage : this.currentWeek - 1
    this.currentPage = Math.max(0, Math.min(targetPage, weeks.length - 1))
    this.hasSchedule = true
  }

  private async getData(): Promise<void> {
    if (this.isLoading) {
      return
    }
    this.isLoading = true
    const request = ++this.requestId
    const owner = this.data.mobileSession.userCode
    try {
      const schedule = await network.getLessonData()
      if (request !== this.requestId || (owner && owner !== this.data.mobileSession.userCode)) {
        return
      }
      if (!schedule || !validLessonData(schedule)) {
        if (this.hasSchedule) {
          showToast($r('app.string.lesson_cache_fallback'))
        }
        return
      }
      this.applySchedule(schedule)
      this.snapshot.semesterId = this.data.mobileSession.currentSemesterId
      this.snapshot.lastSync = Date.now()
      saveScheduleSnapshot(this.snapshot)
      this.data.scheduleRevision++
    } catch (_) {
      austLogger.addLog('LessonPage', 'schedule refresh failed', true)
      if (request === this.requestId && this.hasSchedule) {
        showToast($r('app.string.lesson_cache_fallback'))
      }
    } finally {
      if (request === this.requestId) {
        this.isLoading = false
      }
    }
  }

  private weekLabel(week: number): string {
    return globalContext.resourceManager.getStringSync($r('app.string.lesson_week').id).replace('%s', week.toString())
  }

  private selectWeek(): void {
    const options: string[] = []
    for (let i = 0; i < this.lazyTables.totalCount(); i++) {
      const table = this.lazyTables.getData(i)
      options.push(this.weekLabel(table.week) + '  ·  ' + MillisecondsToDate(table.startDate) +
        ' – ' + MillisecondsToDate(lessonDate(table.startDate, 6)))
    }
    this.getUIContext().showTextPickerDialog({
      range: options,
      selected: this.currentPage,
      canLoop: false,
      systemMaterial: floatingMaterial(),
      onAccept: (value: TextPickerResult) => {
        const index = Array.isArray(value.index) ? value.index[0] : value.index
        if (typeof index === 'number' && index >= 0 && index < this.lazyTables.totalCount()) {
          this.controller.changeIndex(index, true)
        }
      }
    })
  }

  private showLesson(lesson: LessonItem, week: LessonWeek): void {
    const date = MillisecondsToDate(lessonDate(week.startDate, lesson.weekday))
    const time = this.timeTable[lesson.startClass].start + ' – ' + this.timeTable[lesson.endClass].end
    const details = [date + ' ' + this.weekdays[lesson.weekday] + '  ' + time, lesson.classroom, lesson.teacher]
    if (lesson.ignore) {
      details.push(globalContext.resourceManager.getStringSync($r('app.string.ignore').id))
    }
    this.getUIContext().showAlertDialog({
      title: lesson.name,
      message: details.filter((line: string) => line.length > 0).join('\n'),
      primaryButton: {
        value: lesson.ignore ? $r('app.string.cancel_ignore') : $r('app.string.ignore'),
        action: () => this.toggleIgnore(lesson)
      },
      secondaryButton: {
        value: $r('app.string.cancel'),
        action: () => {}
      }
    })
  }

  private toggleIgnore(lesson: LessonItem): void {
    const key = lessonKey(lesson)
    const current = this.lessonList.find((item: LessonItem) => lessonKey(item) === key)
    if (!current) {
      return
    }
    current.ignore = !current.ignore
    this.lessonList = this.lessonList.slice()
    if (this.snapshot.schedule) {
      this.snapshot.schedule.lessons = this.lessonList
      saveScheduleSnapshot(this.snapshot)
    }
    this.data.scheduleRevision++
  }

  private calendarEvents(existing: calendarManager.Event[]): calendarManager.Event[] {
    const recorded = new Set<string>()
    for (const event of existing) {
      recorded.add(calendarKey(event))
    }
    const events: calendarManager.Event[] = []
    const first = new Date(this.termStart)
    const day = new Date(this.termStart)
    for (const lesson of this.lessonList) {
      const start = this.timeTable[lesson.startClass]?.start
      const end = this.timeTable[lesson.endClass]?.end
      if (lesson.ignore || !start || !end || start === '--' || end === '--' || start >= end) {
        continue
      }
      const startOffset = HHMMToMilliseconds(start)
      const endOffset = HHMMToMilliseconds(end)
      for (const week of lesson.week) {
        if (week < 1 || week > this.lazyTables.totalCount()) {
          continue
        }
        const dayOfMonth = first.getDate() + (week - 1) * 7 + lesson.weekday
        day.setFullYear(first.getFullYear(), first.getMonth(), dayOfMonth)
        const event: calendarManager.Event = {
          type: calendarManager.EventType.NORMAL,
          startTime: day.setHours(0, 0, 0, startOffset),
          endTime: day.setHours(0, 0, 0, endOffset),
          title: lesson.name,
          location: { location: lesson.classroom || '' },
          description: lesson.teacher || ''
        }
        const key = calendarKey(event)
        if (!recorded.has(key)) {
          recorded.add(key)
          events.push(event)
        }
      }
    }
    return events
  }

  private async addToCalendar(): Promise<void> {
    if (this.isLoading) {
      return
    }
    this.isLoading = true
    const request = ++this.requestId
    try {
      const permissions: Permissions[] = ['ohos.permission.READ_CALENDAR', 'ohos.permission.WRITE_CALENDAR']
      const manager = abilityAccessCtrl.createAtManager()
      const result = await manager.requestPermissionsFromUser(globalContext, permissions)
      if (result.authResults[0] !== 0 || result.authResults[1] !== 0) {
        showToast($r('app.string.permission_denied'))
        return
      }
      showToast($r('app.string.adding_tip'))
      const calendarMgr = calendarManager.getCalendarManager(globalContext)
      const account: calendarManager.CalendarAccount = {
        name: 'AUSTHelperLesson',
        type: calendarManager.CalendarType.LOCAL,
        displayName: globalContext.resourceManager.getStringSync($r('app.string.EntryAbility_label').id) + ' - ' +
          globalContext.resourceManager.getStringSync($r('app.string.school_timetable').id)
      }
      let calendar: calendarManager.Calendar
      try {
        calendar = await calendarMgr.getCalendar(account)
      } catch (_) {
        calendar = await calendarMgr.createCalendar(account)
      }
      const events = this.calendarEvents(await calendar.getEvents())
      if (request !== this.requestId) {
        return
      }
      if (events.length === 0) {
        showToast($r('app.string.no_schedule_needs_to_be_added'))
        return
      }
      await calendar.addEvents(events)
      showToast($r('app.string.added_to_calendar'))
    } catch (_) {
      austLogger.addLog('LessonPage', 'calendar export failed', true)
      showToast($r('app.string.add_failed'))
    } finally {
      if (request === this.requestId) {
        this.isLoading = false
      }
    }
  }

  @Computed
  get outsideTerm(): boolean {
    return this.currentWeek < 1 || this.currentWeek > this.lazyTables.totalCount()
  }

  @Computed
  get headerHeight(): number {
    return WEEK_CONTROLS_HEIGHT + (this.listMode ? 0 : WEEK_HEADER_HEIGHT) + (this.outsideTerm ? 24 : 0)
  }

  @Builder
  private weekHeading() {
    if (this.currentPage < this.lazyTables.totalCount()) {
      Column() {
        Row() {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(18).fontColor([$r('app.color.text_color')])
          }
          .size({ width: WEEK_BUTTON_SIZE, height: WEEK_BUTTON_SIZE })
          .buttonStyle(ButtonStyleMode.NORMAL)
          .backgroundColor(Color.Transparent)
          .enabled(this.currentPage > 0)
          .accessibilityText($r('app.string.campus_previous_week'))
          .onClick(() => this.controller.changeIndex(this.currentPage - 1, true))
          Button({ type: ButtonType.Capsule }) {
            Stack({ alignContent: Alignment.End }) {
              Text(this.weekLabel(this.currentPage + 1)).fontSize(16).fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_color'))
                .padding({ left: 18, right: 18 })
              SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(12).fontColor([$r('app.color.text_color')])
            }
          }
          .buttonStyle(ButtonStyleMode.NORMAL)
          .backgroundColor(Color.Transparent)
          .padding({ left: 8, right: 8 }).height(WEEK_BUTTON_SIZE)
          .constraintSize({ minWidth: 108 })
          .accessibilityText(this.weekLabel(this.currentPage + 1))
          .onClick(() => this.selectWeek())
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(18).fontColor([$r('app.color.text_color')])
          }
          .size({ width: WEEK_BUTTON_SIZE, height: WEEK_BUTTON_SIZE })
          .buttonStyle(ButtonStyleMode.NORMAL)
          .backgroundColor(Color.Transparent)
          .enabled(this.currentPage + 1 < this.lazyTables.totalCount())
          .accessibilityText($r('app.string.campus_next_week'))
          .onClick(() => this.controller.changeIndex(this.currentPage + 1, true))
        }
        .height(WEEK_BUTTON_SIZE)
        .margin({ top: (WEEK_CONTROLS_HEIGHT - WEEK_BUTTON_SIZE) / 2, bottom: (WEEK_CONTROLS_HEIGHT - WEEK_BUTTON_SIZE) / 2 })
        .borderRadius(WEEK_BUTTON_SIZE / 2)
        .backgroundEffect({ radius: 18, saturation: 1.6, color: $r('app.color.glass_surface') })
        .border({ width: 0.85, color: $r('app.color.glass_rim') })
        .systemMaterial(floatingMaterial())
        if (!this.listMode) {
          this.weekHeader(this.lazyTables.getData(this.currentPage))
        }
        if (this.outsideTerm) {
          Text(this.currentWeek < 1 ? $r('app.string.semester_not_yet_begun') : $r('app.string.semester_ended'))
            .fontSize(13)
            .height(24)
            .fontColor($r('sys.color.font_secondary'))
        }
      }.width('100%')
    }
  }

  @Builder
  private weekHeader(table: LessonWeek) {
    Row() {
      Text($r('app.string.campus_month', new Date(table.startDate).getMonth() + 1))
        .fontSize(12).fontColor($r('sys.color.font_secondary')).width(TIME_COLUMN_WIDTH).textAlign(TextAlign.Center)
      ForEach(this.weekdays, (name: string, weekday: number) => {
        Column({ space: 3 }) {
          Text(name)
            .minFontSize(10).maxFontSize(14)
            .maxLines(1)
            .fontWeight(FontWeight.Medium)
            .fontColor(weekday === this.currentWeekday && this.currentWeek === table.week ?
              Color.White : $r('app.color.text_color'))
          Text(new Date(lessonDate(table.startDate, weekday)).getDate().toString())
            .minFontSize(12).maxFontSize(16).fontWeight(FontWeight.Medium)
            .maxLines(1)
            .opacity(0.8)
            .fontColor(weekday === this.currentWeekday && this.currentWeek === table.week ?
              Color.White : $r('app.color.text_color'))
        }
        .layoutWeight(1)
        .height(44)
        .justifyContent(FlexAlign.Center)
        .borderRadius(10)
        .backgroundColor(weekday === this.currentWeekday && this.currentWeek === table.week ?
          $r('app.color.agenda_surface') : Color.Transparent)
      }, (name: string) => name)
    }.height(WEEK_HEADER_HEIGHT).width('100%').padding({ left: GRID_SIDE_INSET, right: GRID_SIDE_INSET })
  }

  @Builder
  private lessonCard(lesson: LessonItem) {
    Column({ space: 2 }) {
      Text(lesson.name)
        .decoration({ type: lesson.ignore ? TextDecorationType.LineThrough : undefined })
        .fontSize(12)
        .lineHeight(15)
        .maxLines(lesson.startClass === lesson.endClass ? 2 : 4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontWeight(FontWeight.Medium)
        .fontColor(lesson.startClass % 4 < 2 ? $r('app.color.main_color') : $r('app.color.accent_indigo'))
      Text(lesson.classroom)
        .fontSize(11)
        .lineHeight(14)
        .maxLines(lesson.startClass === lesson.endClass ? 1 : 3)
        .fontColor($r('app.color.text_color'))
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (lesson.teacher && lesson.startClass !== lesson.endClass) {
        Text(lesson.teacher)
          .fontSize(10)
          .lineHeight(12)
          .maxLines(2)
          .opacity(0.8)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .borderRadius(8)
    .backgroundColor(lesson.startClass % 4 < 2 ? $r('app.color.brand_tint') : $r('app.color.indigo_tint'))
    .alignItems(HorizontalAlign.Start)
    .size({ width: '100%', height: '100%' })
    .padding({ left: 3, right: 3, top: 3, bottom: 2 })
  }

  @Builder
  private weekGrid(table: LessonWeek) {
    Scroll() {
      Row() {
        Column() {
          ForEach(this.timeTable, (slot: LessonTimeItem, index: number) => {
            Column({ space: 2 }) {
              Text((index + 1).toString()).fontSize(16).fontWeight(FontWeight.Medium)
              Text(slot.start).fontSize(10).opacity(0.8)
              Text(slot.end).fontSize(10).opacity(0.8)
            }.height(LESSON_ROW_HEIGHT).justifyContent(FlexAlign.Center)
          }, (slot: LessonTimeItem) => slot.index + '|' + slot.start + '|' + slot.end)
        }.width(TIME_COLUMN_WIDTH)

        Stack() {
          Column() {
            ForEach(this.timeTable, (slot: LessonTimeItem) => {
              Row() {
                ForEach(this.weekdays, (weekday: string) => {
                  Column() {}
                    .height(LESSON_ROW_HEIGHT - 4).layoutWeight(1)
                    .backgroundColor($r('app.color.list_item_color')).borderRadius(9)
                    .margin({ left: 2, right: 2 }).opacity(0.65)
                }, (weekday: string) => weekday)
              }.width('100%').height(LESSON_ROW_HEIGHT)
            }, (slot: LessonTimeItem) => slot.index)
          }.width('100%').hitTestBehavior(HitTestMode.None)
          Grid() {
            ForEach(this.lessonList.filter((item: LessonItem) => item.week.includes(table.week)), (lesson: LessonItem) => {
              GridItem() {
                this.lessonCard(lesson)
              }
              .onDragStart((event) => {
                const data = new unifiedDataChannel.PlainText()
                data.textContent = lesson.name + '\n' + lesson.teacher + '\n' + lesson.classroom
                event.setData(new unifiedDataChannel.UnifiedData(data))
              })
              .bindContextMenu(this.longPressMenu(lesson), ResponseType.LongPress,
                { previewAnimationOptions: { hoverScale: [1.0, 0.95] } })
              .bindContextMenu(this.longPressMenu(lesson), ResponseType.RightClick)
              .opacity(lesson.ignore ? 0.5 : 1)
              .padding(2)
              .columnStart(lesson.weekday)
              .columnEnd(lesson.weekday)
              .rowStart(lesson.startClass)
              .rowEnd(lesson.endClass)
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
              .onClick(() => this.showLesson(lesson, table))
            }, (lesson: LessonItem) => lessonKey(lesson) + '|' + String(lesson.ignore))
          }
          .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
          .rowsTemplate(this.rowsTemplateString)
          .width('100%').height('100%')
        }
        .layoutWeight(1)
        .height(LESSON_ROW_HEIGHT * this.timeTable.length)
      }.alignItems(VerticalAlign.Top).width('100%')
    }
    .scrollBar(BarState.Off)
    .layoutWeight(1)
    .edgeEffect(EdgeEffect.Spring)
    .contentStartOffset(pageStartOffset() + this.headerHeight)
    .contentEndOffset(pageEndOffset(this.embedded ? TAB_CLEARANCE : 16))
    .align(Alignment.Top)
  }

  private weekLessons(week: number): LessonItem[] {
    return this.lessonList.filter((item: LessonItem) => item.week.includes(week))
      .sort((a: LessonItem, b: LessonItem) => a.weekday - b.weekday || a.startClass - b.startClass)
  }

  @Builder
  private weekList(table: LessonWeek) {
    List({ space: 10 }) {
      ForEach(this.weekLessons(table.week), (lesson: LessonItem) => {
        ListItem() {
          Column({ space: 6 }) {
            Text(this.weekdays[lesson.weekday] + '  ' + MillisecondsToDate(lessonDate(table.startDate, lesson.weekday)) +
              '  ·  ' + this.timeTable[lesson.startClass].start + ' – ' + this.timeTable[lesson.endClass].end)
              .fontSize(14).fontColor($r('app.color.main_color'))
            Text(lesson.name).fontSize(18).fontWeight(FontWeight.Medium)
              .decoration({ type: lesson.ignore ? TextDecorationType.LineThrough : undefined })
            Text(lesson.classroom + '  ' + lesson.teacher).fontSize(15).fontColor($r('sys.color.font_secondary'))
          }
          .width('100%').padding(16).alignItems(HorizontalAlign.Start)
          .backgroundColor($r('app.color.card_back_color')).borderRadius(18)
          .opacity(lesson.ignore ? 0.6 : 1)
        }.onClick(() => this.showLesson(lesson, table))
      }, (lesson: LessonItem) => lessonKey(lesson) + '|' + String(lesson.ignore))
    }
    .layoutWeight(1).width('100%').padding({ left: 10, right: 10 })
    .contentStartOffset(pageStartOffset() + this.headerHeight)
    .contentEndOffset(pageEndOffset(this.embedded ? TAB_CLEARANCE : 16))
  }

  build() {
    PageDestination({
      embedded: this.embedded,
      title: $r('app.string.school_timetable'),
      header: this.hasSchedule && this.lessonList.length > 0 ?
        { builder: (): void => this.weekHeading(), height: this.headerHeight } : undefined,
      onShown: () => {
        if (this.hasSchedule) {
          this.updateToday()
        }
      },
      menus: !this.hasSchedule && !this.data.mobileLoggedIn ? [] : [
        {
          value: this.listMode ? $r('app.string.campus_week_view') : $r('app.string.campus_list_view'),
          symbolIcon: new SymbolGlyphModifier(this.listMode ? $r('sys.symbol.square_grid_2x2') : $r('sys.symbol.list_bullet')),
          action: () => { this.listMode = !this.listMode },
          isEnabled: this.lessonList.length > 0
        },
        {
          value: $r('app.string.add_to_calendar'),
          symbolIcon: new SymbolGlyphModifier($r('sys.symbol.calendar_badge_plus')),
          action: () => this.addToCalendar(),
          isEnabled: !this.isLoading && this.lessonList.length > 0
        },
        {
          value: $r('app.string.back_to_today'),
          symbolIcon: new SymbolGlyphModifier($r('sys.symbol.today_circle_fill')),
          action: () => {
            this.controller.changeIndex(this.currentWeek - 1, true)
          },
          isEnabled: this.lessonList.length > 0 && this.currentPage + 1 !== this.currentWeek &&
            this.currentWeek > 0 && this.currentWeek <= this.lazyTables.totalCount()
        },
        {
          value: $r('app.string.refresh'),
          symbolIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_clockwise')),
          action: () => this.getData(),
          isEnabled: !this.isLoading && this.data.mobileLoggedIn
        }
      ]
    }) {
      Column() {
        if (this.hasSchedule && this.lessonList.length > 0) {
          Swiper(this.controller) {
            LazyForEach(this.lazyTables, (table: LessonWeek) => {
              Column() {
                if (this.lessonList.some((lesson: LessonItem) => lesson.week.includes(table.week))) {
                  if (this.listMode) {
                    this.weekList(table)
                  } else {
                    this.weekGrid(table)
                  }
                } else {
                  Column({ space: 12 }) {
                    SymbolGlyph($r('sys.symbol.calendar')).fontSize(36).fontColor([$r('app.color.main_color')])
                    Text($r('app.string.lesson_week_empty')).fontSize(17).fontColor($r('app.color.text_color'))
                  }.layoutWeight(1).justifyContent(FlexAlign.Center)
                }
              }.size({ width: '100%', height: '100%' }).padding({ left: GRID_SIDE_INSET, right: GRID_SIDE_INSET })
            }, (table: LessonWeek) => table.startDate.toString())
          }
          .indicator(false)
          .cachedCount(1)
          .onAnimationStart((index: number, target: number) => {
            const next = target + Math.sign(target - index)
            if (next >= 0 && next < this.lazyTables.totalCount() && target !== index) {
              this.controller.preloadItems([next]).catch(() => {})
            }
          })
          .width('100%')
          .layoutWeight(1)
          .loop(false)
          .index(this.currentPage)
          .onChange((index) => {
            this.currentPage = index
          })
        } else if (this.hasSchedule) {
          Text($r('app.string.lesson_no_classes')).fontSize(18).fontWeight(FontWeight.Medium)
        } else if (this.isLoading) {
          LoadingProgress().size({ width: 56, height: 56 })
        } else if (!this.data.mobileLoggedIn) {
          LoginPrompt({
            icon: $r('sys.symbol.graduationcap_fill'),
            message: $r('app.string.campus_academic_hint'),
            onLogin: () => indexPathStack.pushPathByName('loginPage', undefined)
          })
        } else {
          Column({ space: 16 }) {
            Text($r('app.string.acquisition_failed')).fontSize(18).fontWeight(FontWeight.Medium)
            Button($r('app.string.retry'))
              .attributeModifier(secondaryGlass)
              .onClick(() => this.getData())
          }.transition(riseIn())
        }
      }
      .width('100%')
      .attributeModifier(pageBodyMod)
      .justifyContent(FlexAlign.Center)
    }
  }

  @Builder
  longPressMenu(item: LessonItem) {
    Menu() {
      MenuItem({ content: item.ignore ? $r('app.string.cancel_ignore') : $r('app.string.ignore') })
        .onClick(() => this.toggleIgnore(item))
    }
  }
}
