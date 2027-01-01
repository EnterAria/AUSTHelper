import {
  AcademicInfo, cachedExams, cachedTodaySchedule, ExamItem, HHMMToMilliseconds, LessonData, LessonItemCard, MillisecondsToDate,
  MobileJwSession, network, remainingClasses, saveTodaySchedule, upcomingExams, UserData, userData, weekNumber
} from 'core'
import { formBindingData, formProvider } from '@kit.FormKit'
import {
  HdsNavigation, HdsNavigationMenuItemOptions, HdsNavigationTitleMode, IconStyleMode, TitleSize
} from '@kit.UIDesignKit'
import { preferencesUtil } from 'preference'
import { getCurrentWeekdayText, getGreeting } from '../util/ToolsUtil'
import { academicProgressShareData, indexNavigation, indexPathStack } from '../util/ShareData'
import { keepIgnoredLessons, lessonTimeTable, validLessonData } from '../util/LessonSchedule'
import { windowsUtil } from '../util/WindowsUtil'
import { agendaMod, austTheme, listCardMod, pageBodyMod, pageEndOffset, riseIn } from '../component/LightStyles'
import { immersiveTitleStyle } from '../component/PageDestination'
import { SymbolGlyphModifier } from '@kit.ArkUI'
import { SchoolSeal } from '../component/SchoolSeal'
import { DecorBar } from '../component/DecorBar'
import { AvatarState, avatarState } from '../util/Avatar'

function openPage(name: string): void {
  indexPathStack.clear(false)
  indexPathStack.pushPathByName(name, undefined)
}

async function refreshStudyWidgets(): Promise<void> {
  try {
    const forms = await formProvider.getPublishedRunningFormInfos()
    const update = formBindingData.createFormBindingData({ autoUpdate: Date.now() })
    for (const form of forms) {
      if (form.formName === 'widgetClass' || form.formName === 'widgetExam') {
        formProvider.updateForm(form.formId, update).catch(() => {})
      }
    }
  } catch {
    // 桌面服务暂不可用时，卡片仍会在下一次定时刷新时读取本地快照。
  }
}

function metric(value: number): string {
  if (!Number.isFinite(value) || value < 0) {
    return '--'
  }
  return Number(value.toFixed(2)).toString()
}

@Entry
@ComponentV2
struct Index {
  @Local private avatar: AvatarState = avatarState
  @Local private data: UserData = userData
  @Local private now: number = Date.now()
  @Local private restoring: boolean = true
  private timer: number = -1
  private readonly homeScroller: Scroller = new Scroller()

  aboutToAppear(): void {
    this.syncAvatar()
    this.restore()
  }

  @Monitor('data.mobileSession', 'data.mobileLoggedIn')
  private syncAvatar(): void {
    this.avatar.syncAccount()
  }

  private async restore(): Promise<void> {
    this.restoring = true
    await network.restoreLoginState().catch(() => false)
    this.restoring = false
    indexNavigation.showDefault(this.data.mobileLoggedIn)
  }

  @Monitor('data.scheduleRevision', 'data.examRevision')
  private refreshWidgets(): void {
    refreshStudyWidgets()
  }

  onPageShow(): void {
    this.now = Date.now()
    if (this.timer < 0) {
      this.timer = setInterval(() => {
        this.now = Date.now()
      }, 30000)
    }
  }

  onPageHide(): void {
    clearInterval(this.timer)
    this.timer = -1
  }

  aboutToDisappear(): void {
    this.onPageHide()
  }

  private headerMenu(): HdsNavigationMenuItemOptions[] {
    const items: HdsNavigationMenuItemOptions[] = []
    if (this.data.mobileLoggedIn) {
      items.push({
        content: {
          icon: this.avatar.photo ?? $r('sys.symbol.person'),
          type: this.avatar.photo ? IconStyleMode.LARGE : IconStyleMode.NORMAL,
          label: $r('app.string.personal_information'),
          action: () => openPage('profilePage')
        }
      })
    }
    items.push({
      content: {
        icon: $r('sys.symbol.gearshape'),
        label: $r('app.string.settings'),
        action: () => openPage('settingsPage')
      }
    })
    return items
  }

  private onModeChange(mode: NavigationMode): void {
    indexNavigation.split = mode === NavigationMode.Split
    if (!this.restoring) {
      indexNavigation.showDefault(this.data.mobileLoggedIn)
    }
  }

  private homeTitle(): ResourceStr {
    return this.data.mobileLoggedIn ? getGreeting(this.getUIContext().getHostContext(), this.now) +
      ' ' + (this.data.userInfo.name || '') : $r('app.string.EntryAbility_label')
  }

  private homeDate(): string {
    return MillisecondsToDate(this.now) + '  ·  ' +
      getCurrentWeekdayText(this.getUIContext().getHostContext(), this.now)
  }

  private standardMenu(): NavigationMenuItem[] {
    const items: NavigationMenuItem[] = []
    if (this.data.mobileLoggedIn) {
      items.push({
        symbolIcon: new SymbolGlyphModifier($r('sys.symbol.person')),
        value: $r('app.string.personal_information'),
        action: () => openPage('profilePage')
      })
    }
    items.push({
      symbolIcon: new SymbolGlyphModifier($r('sys.symbol.gearshape')),
      value: $r('app.string.settings'),
      action: () => openPage('settingsPage')
    })
    return items
  }

  @Builder
  private home() {
    Scroll(this.homeScroller) {
      Column({ space: 14 }) {
        if (this.data.mobileLoggedIn) {
          ForEach([this.data.mobileSession], (session: MobileJwSession) => {
            Dashboard({ now: this.now, owner: session.userCode })
          }, (session: MobileJwSession) => session.userCode + ':' + session.loginAt)
        } else {
          Stack({ alignContent: Alignment.End }) {
            SchoolSeal()
            Column({ space: 12 }) {
              Text($r('app.string.home_login_title'))
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
              Text($r('app.string.home_login_desc'))
                .fontSize(15)
                .fontColor(Color.White)
                .opacity(0.92)
                .width('76%')
              if (this.restoring) {
                LoadingProgress().color(Color.White).size({ width: 40, height: 40 })
              } else {
                Button($r('app.string.go_login'))
                  .backgroundColor(Color.White)
                  .fontColor($r('app.color.agenda_surface'))
                  .height(44)
                  .padding({ left: 24, right: 24 })
                  .onClick(() => openPage('loginPage'))
              }
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding(22)
          }
          .width('100%')
          .attributeModifier(agendaMod)
          Shortcuts()
        }
      }.width('100%').padding({ top: 74 })
    }
    .align(Alignment.Top)
    .contentEndOffset(pageEndOffset())
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .padding({ left: 16, right: 16 })
    .attributeModifier(pageBodyMod)
    .width('100%')
    .backgroundColor($r('app.color.start_window_background'))
    .expandSafeArea([SafeAreaType.SYSTEM])
  }

  build() {
    WithTheme({ theme: austTheme }) {
      Stack({ alignContent: Alignment.Top }) {
        if (windowsUtil.isPC) {
          DecorBar().zIndex(2)
        }
        if (canIUse('SystemCapability.UIDesign.HDSComponent.Core')) {
          HdsNavigation(indexPathStack) {
            this.home()
          }
          .onNavigationModeChange((mode) => this.onModeChange(mode))
          .navBarWidth(450)
          .navBarWidthRange({ minWidth: 360, maxWidth: 680 })
          .titleBar({
            content: {
              title: {
                mainTitle: this.homeTitle(),
                subTitle: this.homeDate(),
                mainTitleSize: TitleSize.TITLE_ML
              },
              menu: { value: this.headerMenu() }
            },
            style: immersiveTitleStyle()
          })
          .bindToScrollable([this.homeScroller])
          .hideBackButton(true)
          .titleMode(HdsNavigationTitleMode.MINI)
          .padding({ top: windowsUtil.isPC ? windowsUtil.windowTopRect : 0 })
          .height('100%')
          .width('100%')
        } else {
          Navigation(indexPathStack) {
            this.home()
          }
          .onNavigationModeChange((mode) => this.onModeChange(mode))
          .navBarWidth(450)
          .navBarWidthRange([360, 680])
          .title({ main: this.homeTitle(), sub: this.homeDate() }, { barStyle: BarStyle.STACK })
          .menus(this.standardMenu())
          .hideBackButton(true)
          .titleMode(NavigationTitleMode.Mini)
          .height('100%')
          .width('100%')
        }
      }
    }
  }
}

@ComponentV2
struct Shortcuts {
  @Local private data: UserData = userData

  @Builder
  link(label: Resource, icon: Resource, page: string, indigo: boolean) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 9 }) {
        Stack() {
          SymbolGlyph(icon).fontSize(23)
            .fontColor([indigo ? $r('app.color.accent_indigo') : $r('app.color.main_color')])
        }
        .size({ width: 46, height: 46 })
        .backgroundColor(indigo ? $r('app.color.indigo_tint') : $r('app.color.brand_tint'))
        .borderRadius(16)
        Text(label)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_color'))
          .maxLines(2)
          .textAlign(TextAlign.Center)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%')
    }
    .backgroundColor(Color.Transparent)
    .constraintSize({ minHeight: 88 })
    .padding({ top: 4, bottom: 4, left: 2, right: 2 })
    .borderRadius(12)
    .layoutWeight(1)
    .accessibilityText(label)
    .onClick(() => openPage(page))
  }

  build() {
    Row() {
      this.link($r('app.string.school_timetable'), $r('sys.symbol.calendar'), 'lessonPage', false)
      if (this.data.mobileLoggedIn) {
        this.link($r('app.string.transcript'), $r('sys.symbol.doc_text'), 'scorePage', true)
        this.link($r('app.string.free_room_query'), $r('sys.symbol.building'), 'freeRoomPage', false)
      } else {
        this.link($r('app.string.exam_schedule'), $r('sys.symbol.calendar_badge_clock'), 'examPage', true)
      }
      this.link($r('app.string.second_classroom'), $r('sys.symbol.person_2'), 'secondClassPage', this.data.mobileLoggedIn)
    }
    .alignItems(VerticalAlign.Top)
    .width('100%')
    .padding({ top: 12, bottom: 12, left: 6, right: 6 })
    .attributeModifier(listCardMod)
  }
}

@ComponentV2
struct Dashboard {
  @Param now: number = 0
  @Param owner: string = ''
  @Local private data: UserData = userData
  @Local private classes: LessonItemCard[] = []
  @Local private exams: ExamItem[] = []
  @Local private week: number = 0
  @Local private synced: boolean = false
  @Local private examsSynced: boolean = false
  @Local private loading: boolean = false
  @Local private progress: AcademicInfo | undefined = undefined
  @Local private progressLoading: boolean = false
  private schedule: LessonData | undefined = undefined
  private examList: ExamItem[] = []
  private day: string = ''
  private request: number = 0

  aboutToAppear(): void {
    this.readSchedule()
    this.readExams()
    this.refresh()
  }

  aboutToDisappear(): void {
    this.request++
  }

  @Monitor('data.scheduleRevision')
  private readSchedule(): void {
    this.schedule = cachedTodaySchedule()
    this.synced = !!this.schedule
    this.updateClock()
  }

  @Monitor('data.examRevision')
  private readExams(): void {
    this.examList = cachedExams()
    this.exams = upcomingExams(this.examList, this.now)
    this.examsSynced = true
  }

  @Monitor('now')
  private updateClock(): void {
    const date = new Date(this.now)
    const nextDay = date.toDateString()
    if (this.day && this.day !== nextDay) {
      this.day = nextDay
      this.schedule = cachedTodaySchedule()
      this.refresh()
    }
    this.day = nextDay
    this.week = this.schedule ? weekNumber(this.schedule.firstDay, date) : 0
    this.classes = this.schedule ? remainingClasses(this.schedule, date) : []
    this.exams = upcomingExams(this.examList, this.now)
  }

  private async refresh(): Promise<void> {
    const id = ++this.request
    this.loading = true
    this.loadProgress()
    try {
      await Promise.all([this.loadLessons(id), this.loadExams(id)])
    } finally {
      if (id === this.request) {
        this.loading = false
        if (this.synced || this.examsSynced) {
          refreshStudyWidgets()
        }
      }
    }
  }

  private async loadLessons(id: number): Promise<void> {
    const revision = this.data.scheduleRevision
    const schedule = await network.getTodayLessons().catch(() => undefined)
    if (id !== this.request || this.owner !== this.data.mobileSession.userCode || revision !== this.data.scheduleRevision) {
      return
    }
    this.synced = !!schedule && validLessonData(schedule)
    if (schedule && this.synced) {
      if (this.schedule?.firstDay === schedule.firstDay) {
        keepIgnoredLessons(this.schedule.lessons, schedule.lessons)
      }
      schedule.timeTable = lessonTimeTable(schedule)
      this.schedule = schedule
      saveTodaySchedule(schedule)
      this.updateClock()
    }
  }

  private async loadExams(id: number): Promise<void> {
    const revision = this.data.examRevision
    const exams = await network.getExams().catch(() => undefined)
    if (id !== this.request || this.owner !== this.data.mobileSession.userCode || revision !== this.data.examRevision) {
      return
    }
    this.examsSynced = !!exams
    if (exams) {
      this.examList = exams
      this.exams = upcomingExams(exams, this.now)
      preferencesUtil.putPreferencesValue('aust', 'examList', exams)
    }
  }

  private async loadProgress(): Promise<void> {
    if (this.progressLoading) {
      return
    }
    this.progressLoading = true
    const session = this.data.mobileSession
    try {
      const info = await network.getAcademicInfo()
      if (info && session === this.data.mobileSession && this.data.mobileLoggedIn) {
        this.progress = info
        academicProgressShareData.academicInfo = info
      }
    } catch {
      this.progress = undefined
    } finally {
      this.progressLoading = false
    }
  }

  private classLabel(): Resource {
    if (this.classes.length === 0) {
      return $r('app.string.home_today')
    }
    const date = new Date(this.now)
    const elapsed = ((date.getHours() * 60 + date.getMinutes()) * 60 + date.getSeconds()) * 1000
    return HHMMToMilliseconds(this.classes[0].startTime) <= elapsed ?
      $r('app.string.home_now') : $r('app.string.home_next')
  }

  private weekLabel(): string {
    if (this.week < 1 || this.week > (this.schedule?.weekCount || 53)) {
      return ''
    }
    const manager = this.getUIContext().getHostContext()?.resourceManager
    return manager?.getStringSync($r('app.string.lesson_week').id).replace('%s', this.week.toString()) ?? ''
  }

  @Builder
  agenda() {
    Stack({ alignContent: Alignment.End }) {
      SchoolSeal()
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.calendar')).fontSize(18).fontColor([Color.White])
          Text(this.classLabel()).fontSize(15).fontColor(Color.White).layoutWeight(1)
          if (this.loading) {
            LoadingProgress().size({ width: 18, height: 18 }).color(Color.White)
          } else if (!this.synced && this.schedule) {
            Text($r('app.string.home_saved')).fontSize(13).fontColor(Color.White)
          } else {
            Text(this.weekLabel()).fontSize(14).fontColor(Color.White)
          }
        }.width('100%').opacity(0.88)
        if (this.classes.length > 0) {
          Text(this.classes[0].name)
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row({ space: 9 }) {
            Text(this.classes[0].startTime + ' – ' + this.classes[0].endTime)
              .fontSize(18).fontWeight(FontWeight.Medium).fontColor(Color.White)
            Text(this.classes[0].classroom)
              .fontSize(16).fontColor(Color.White).layoutWeight(1)
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.width('100%')
        } else {
          Text(this.schedule ? $r('app.string.lesson_no_more_today') :
            this.loading ? $r('app.string.loading') : $r('app.string.home_unavailable'))
            .fontSize(22).fontColor(Color.White).fontWeight(FontWeight.Bold)
        }
        Row({ space: 6 }) {
          Text($r('app.string.home_open_schedule')).fontSize(14).fontColor(Color.White)
          SymbolGlyph($r('sys.symbol.arrow_right')).fontSize(16).fontColor([Color.White])
        }.margin({ top: 4 }).opacity(0.88)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding(20)
    }
    .width('100%')
    .attributeModifier(agendaMod)
    .accessibilityGroup(true)
    .onClick(() => openPage('lessonPage'))
  }

  @Builder
  examRow() {
    Row({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.calendar_badge_clock')).fontSize(24).fontColor([$r('app.color.main_color')])
      Column({ space: 5 }) {
        Text(this.exams.length > 0 ? $r('app.string.home_next_exam') : $r('app.string.exam_schedule'))
          .fontSize(17).fontWeight(FontWeight.Medium)
        if (this.exams.length > 0) {
          Text(this.exams[0].subject)
            .fontSize(18).fontWeight(FontWeight.Bold).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.exams[0].date + '   ' + this.exams[0].time + '   ' + this.exams[0].local)
            .fontSize(14).opacity(0.76)
          if (!this.examsSynced && !this.loading) {
            Text($r('app.string.home_saved')).fontSize(13).opacity(0.65)
          }
        } else {
          Text(this.loading ? $r('app.string.loading') : this.examsSynced ?
            $r('app.string.home_exam_empty') : $r('app.string.acquisition_failed'))
            .fontSize(14).opacity(0.7)
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(18).fontColor([$r('app.color.text_color')]).opacity(0.55)
    }
    .width('100%')
    .padding(16)
    .attributeModifier(listCardMod)
    .accessibilityGroup(true)
    .onClick(() => openPage('examPage'))
  }

  @Builder
  numberItem(label: Resource, value: string) {
    Column({ space: 5 }) {
      Text(value).fontSize(22).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_color'))
        .maxLines(1).minFontSize(15).maxFontSize(22)
      Text(label).fontSize(13).opacity(0.7)
    }.alignItems(HorizontalAlign.Start).layoutWeight(1)
  }

  @Builder
  progressDetails(info: AcademicInfo) {
    Row({ space: 6 }) {
      this.numberItem($r('app.string.completed_credit'), metric(info.credit))
      this.numberItem($r('app.string.home_courses'), metric(info.subject))
      this.numberItem($r('app.string.gpa'), metric(info.gpa))
    }.width('100%')
    if (info.totalCredit > 0 && info.remainingCredit >= 0) {
      Progress({ value: Math.min(info.credit, info.totalCredit), total: info.totalCredit })
        .color($r('app.color.main_color'))
        .backgroundColor($r('app.color.brand_tint'))
        .style({ strokeWidth: 7, strokeRadius: 4 })
        .width('100%')
      Row({ space: 5 }) {
        Text($r('app.string.remaining_credit')).fontSize(14).opacity(0.7)
        Text(metric(info.remainingCredit)).fontSize(14).fontWeight(FontWeight.Medium)
        Blank()
        Text(metric(info.credit) + ' / ' + metric(info.totalCredit))
          .fontSize(14).fontColor($r('app.color.main_color'))
      }.width('100%')
    } else {
      Text($r('app.string.home_grade_only')).fontSize(13).opacity(0.65)
    }
  }

  @Builder
  studyCard() {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        Text($r('app.string.academic_progress')).fontSize(18).fontWeight(FontWeight.Medium).layoutWeight(1)
        if (this.progressLoading) {
          LoadingProgress().size({ width: 20, height: 20 })
        } else if (!this.progress) {
          Text($r('app.string.retry')).fontSize(15).fontColor($r('app.color.main_color'))
        }
        SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(18).fontColor([$r('app.color.text_color')]).opacity(0.55)
      }.width('100%')
      if (this.progress) {
        this.progressDetails(this.progress)
      } else if (!this.progressLoading) {
        Text($r('app.string.acquisition_failed')).fontSize(15).opacity(0.7)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(18)
    .attributeModifier(listCardMod)
    .accessibilityGroup(true)
    .onClick(() => {
      if (this.progress) {
        academicProgressShareData.academicInfo = this.progress
        openPage('academicProgressPage')
      } else {
        this.loadProgress()
      }
    })
  }

  build() {
    Column({ space: 14 }) {
      if (!this.loading && (!this.synced || !this.examsSynced)) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.wifi_slash')).fontSize(18).fontColor([$r('app.color.text_color')])
          Text($r('app.string.home_offline')).fontSize(14).layoutWeight(1)
          Button($r('app.string.retry')).height(36).onClick(() => this.refresh())
        }.width('100%')
      }
      this.agenda()
      Shortcuts()
      this.examRow()
      this.studyCard()
    }.width('100%').transition(riseIn())
  }
}
