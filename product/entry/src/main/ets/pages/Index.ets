import {
  cachedExams, cachedTodaySchedule, ExamItem, HHMMToMilliseconds, LessonData, LessonItemCard, MillisecondsToDate,
  MobileJwSession, network, remainingClasses, saveTodaySchedule, scClient, SecondClassClient, upcomingExams,
  UserData, userData, weekNumber
} from 'core'
import { formBindingData, formProvider } from '@kit.FormKit'
import { HdsNavigation } from '@kit.UIDesignKit'
import { preferencesUtil } from 'preference'
import { getCurrentWeekdayText, showToast } from '../util/ToolsUtil'
import { indexNavigation, indexPathStack } from '../util/ShareData'
import { keepIgnoredLessons, lessonTimeTable, validLessonData } from '../util/LessonSchedule'
import { windowsUtil } from '../util/WindowsUtil'
import { agendaMod, austTheme, floatingMaterial, listCardMod, pageBodyMod, pageEndOffset, riseIn } from '../component/LightStyles'
import {
  CampusIcon, CampusPage, CampusRow, CampusSection, CampusTab, CampusTint, TAB_HEIGHT, TAB_MARGIN, tabStyle
} from '../component/CampusLayout'
import { SchoolSeal } from '../component/SchoolSeal'
import { DecorBar } from '../component/DecorBar'
import { avatarState } from '../util/Avatar'
import { LessonPage } from './LessonPage'
import { SecondClassHomePage, openSecondClass } from './SecondClassHomePage'
import { LanguagePicker } from './SettingsPage'

function openPage(name: string, param?: string): void {
  indexPathStack.clear(false)
  indexPathStack.pushPathByName(name, param)
}

function openAcademic(name: string, param?: string): void {
  if (!userData.mobileLoggedIn) {
    openPage('loginPage')
    return
  }
  openPage(name, param)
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

@ComponentV2
struct AgendaAction {
  @Param @Require label: Resource
  @Event onOpen: () => void

  build() {
    Button({ type: ButtonType.Capsule }) {
      Row({ space: 9 }) {
        Text(this.label).fontSize(15).fontWeight(FontWeight.Bold).fontColor($r('app.color.campus_end'))
        SymbolGlyph($r('sys.symbol.arrow_right')).fontSize(17).fontColor([$r('app.color.campus_end')])
      }
    }
    .backgroundColor(Color.White)
    .constraintSize({ minHeight: 46 })
    .padding({ left: 20, right: 20 })
    .accessibilityText(this.label)
    .onClick(() => this.onOpen())
  }
}

@Entry
@ComponentV2
struct Index {
  @Local private data: UserData = userData
  @Local private activities: SecondClassClient = scClient
  @Local private now: number = Date.now()
  @Local private restoring: boolean = true
  @Local private currentTab: CampusTab = CampusTab.Home
  @Local private squareRevision: number = 0
  @Local private compact: boolean = false
  private timer: number = -1
  private tabs: TabsController = new TabsController()

  aboutToAppear(): void {
    this.syncAvatar()
    this.restore()
    scClient.restoreSession().catch(() => false)
  }

  @Monitor('data.mobileSession', 'data.mobileLoggedIn')
  private syncAvatar(): void {
    avatarState.syncAccount()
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

  onBackPress(): boolean {
    if (!indexPathStack.size() && this.currentTab !== CampusTab.Home) {
      this.selectTab(CampusTab.Home)
      return true
    }
    return false
  }

  private onModeChange(mode: NavigationMode): void {
    indexNavigation.split = mode === NavigationMode.Split
    if (!this.restoring) {
      indexNavigation.showDefault(this.data.mobileLoggedIn)
    }
  }

  private selectTab(tab: CampusTab): void {
    if (tab === CampusTab.Activities) {
      this.squareRevision++
    }
    this.tabs.changeIndex(tab)
  }

  private confirmActivityLogout(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.second_class_logout'),
      message: $r('app.string.second_class_confirm_logout'),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: {
        value: $r('app.string.logoff'),
        fontColor: $r('sys.color.warning'),
        action: () => {
          this.activities.logout()
          showToast($r('app.string.second_class_logged_out'))
        }
      }
    })
  }

  @Builder
  private loginCard() {
    Stack({ alignContent: Alignment.TopStart }) {
      SchoolSeal(true)
      Column({ space: 16 }) {
        Row({ space: 7 }) {
          SymbolGlyph($r('sys.symbol.calendar')).fontSize(18).fontColor([Color.White])
          Text(MillisecondsToDate(this.now) + '  ' + getCurrentWeekdayText(this.getUIContext().getHostContext(), this.now))
            .fontSize(15).fontWeight(FontWeight.Medium).fontColor(Color.White)
        }.width('100%')
        Column({ space: 7 }) {
          Text($r('app.string.campus_day_schedule')).fontSize(28).fontWeight(FontWeight.Bold).fontColor(Color.White)
          Text($r('app.string.campus_day_hint')).fontSize(15).fontColor(Color.White)
        }.alignItems(HorizontalAlign.Start)
        if (this.restoring) {
          LoadingProgress().color(Color.White).size({ width: 46, height: 46 })
        } else {
          AgendaAction({ label: $r('app.string.home_login_title'), onOpen: () => openPage('loginPage') })
        }
      }.alignItems(HorizontalAlign.Start).width('100%').padding(22)
    }.width('100%').attributeModifier(agendaMod)
  }

  @Builder
  private shortcut(title: Resource, symbol: Resource, tint: CampusTint, page: string) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 9 }) {
        CampusIcon({ symbol: symbol, tint: tint, large: true })
        Text(title)
          .fontSize(15).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_color'))
          .textAlign(TextAlign.Center).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%')
    }
    .backgroundColor(Color.Transparent)
    .constraintSize({ minHeight: 76 })
    .padding({ left: 2, right: 2 })
    .width(this.compact ? '50%' : '25%')
    .borderRadius(16)
    .accessibilityText(title)
    .onClick(() => {
      if (page === 'examPage') {
        openPage(page)
      } else {
        openAcademic(page)
      }
    })
  }

  @Builder
  private home() {
    CampusPage({
      title: $r('app.string.EntryAbility_label'), showAccount: true,
      onAccount: () => this.selectTab(CampusTab.Account)
    }) {
      if (this.data.mobileLoggedIn) {
        ForEach([this.data.mobileSession], (session: MobileJwSession) => {
          Dashboard({
            now: this.now, owner: session.userCode,
            onSchedule: () => this.selectTab(CampusTab.Schedule)
          })
        }, (session: MobileJwSession) => session.userCode + ':' + session.loginAt)
      } else {
        this.loginCard()
      }

      CampusSection({
        title: $r('app.string.campus_study_services'), action: $r('app.string.second_class_my_all'),
        onAction: () => this.selectTab(CampusTab.Study)
      }) {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Start }) {
          this.shortcut($r('app.string.campus_grades'), $r('sys.symbol.ranking_fill'), CampusTint.Blue, 'scorePage')
          this.shortcut($r('app.string.campus_rooms'), $r('sys.symbol.building'), CampusTint.Teal, 'freeRoomPage')
          this.shortcut($r('app.string.academic_progress'), $r('sys.symbol.graduationcap_fill'), CampusTint.Indigo,
            'academicProgressPage')
          this.shortcut($r('app.string.campus_exams'), $r('sys.symbol.calendar_badge_clock'), CampusTint.Amber, 'examPage')
        }
        .width('100%').padding({ left: 8, right: 8, top: 16, bottom: 16 })
        .onAreaChange((_old: Area, area: Area) => {
          const ui = this.getUIContext()
          this.compact = Number(area.width) < 16 + 280 * ui.fp2px(1) / ui.vp2px(1)
        })
      }
      CampusSection({
        title: $r('app.string.second_classroom'), action: $r('app.string.second_class_scan'), scan: true,
        onAction: () => openSecondClass('secondClassScan')
      }) {
        CampusRow({
          title: $r('app.string.second_class_square'), symbol: $r('sys.symbol.compass_circle_fill'),
          onOpen: () => this.selectTab(CampusTab.Activities)
        })
        CampusRow({
          title: $r('app.string.campus_hours_record'), symbol: $r('sys.symbol.medal'), tint: CampusTint.Amber,
          divider: true, onOpen: () => openSecondClass('secondClassScorePage')
        })
      }
    }
  }

  @Builder
  private studentRow() {
    CampusRow({
      title: this.data.mobileLoggedIn ? this.data.userInfo.name || this.data.mobileSession.userCode :
        $r('app.string.home_login_title'),
      subtitle: this.data.mobileLoggedIn ? this.data.mobileSession.userCode : '',
      symbol: $r('sys.symbol.person_crop_circle_fill'),
      onOpen: () => openAcademic('profilePage')
    })
  }

  @Builder
  private study() {
    CampusPage({ title: $r('app.string.campus_tab_study') }) {
      Column() {
        this.studentRow()
      }.width('100%').backgroundColor($r('app.color.card_back_color')).borderRadius(22).clip(true)
      CampusSection({ title: $r('app.string.campus_classes_exams') }) {
        CampusRow({
          title: $r('app.string.school_timetable'), symbol: $r('sys.symbol.calendar'),
          onOpen: () => this.selectTab(CampusTab.Schedule)
        })
        CampusRow({
          title: $r('app.string.campus_exams'), symbol: $r('sys.symbol.calendar_badge_clock'),
          tint: CampusTint.Amber, divider: true, onOpen: () => openPage('examPage')
        })
        CampusRow({
          title: $r('app.string.campus_rooms'), symbol: $r('sys.symbol.building'), tint: CampusTint.Teal,
          divider: true, onOpen: () => openAcademic('freeRoomPage')
        })
      }
      CampusSection({ title: $r('app.string.campus_study_grades') }) {
        CampusRow({
          title: $r('app.string.campus_grades'), symbol: $r('sys.symbol.ranking_fill'),
          onOpen: () => openAcademic('scorePage')
        })
        CampusRow({
          title: $r('app.string.academic_progress'), symbol: $r('sys.symbol.graduationcap_fill'),
          tint: CampusTint.Indigo, divider: true, onOpen: () => openAcademic('academicProgressPage')
        })
        CampusRow({
          title: $r('app.string.campus_plan'), symbol: $r('sys.symbol.book_pages_fill'),
          tint: CampusTint.Teal, divider: true, onOpen: () => openAcademic('academicProgressPage', 'curriculum')
        })
      }
    }
  }

  @Builder
  private account() {
    CampusPage({ title: $r('app.string.campus_tab_account') }) {
      CampusSection({ title: $r('app.string.campus_academic') }) {
        this.studentRow()
        if (this.data.mobileLoggedIn) {
          CampusRow({
            title: $r('app.string.login_edit'), symbol: $r('sys.symbol.person'), divider: true,
            onOpen: () => openPage('loginPage')
          })
        }
      }
      CampusSection({ title: $r('app.string.second_classroom') }) {
        if (this.activities.session.hasToken()) {
          CampusRow({
            title: this.activities.session.userName || this.activities.session.account,
            subtitle: this.activities.session.account, symbol: $r('sys.symbol.person_2_fill'),
            onOpen: () => openSecondClass('secondClassScorePage')
          })
          CampusRow({
            title: $r('app.string.second_class_logout'), symbol: $r('sys.symbol.arrow_right_and_square'),
            divider: true, onOpen: () => this.confirmActivityLogout()
          })
        } else {
          CampusRow({
            title: $r('app.string.second_class_login_title'), symbol: $r('sys.symbol.person_2_fill'),
            onOpen: () => openPage('secondClassLoginPage')
          })
        }
      }
      CampusSection({ title: $r('app.string.campus_app') }) {
        LanguagePicker()
        CampusRow({
          title: $r('app.string.diagnostic_logs'), symbol: $r('sys.symbol.doc_text'), divider: true,
          onOpen: () => openPage('logPage')
        })
        CampusRow({
          title: $r('app.string.settings'), symbol: $r('sys.symbol.gearshape'), divider: true,
          onOpen: () => openPage('settingsPage')
        })
      }
      Text($r('app.string.campus_version')).fontSize(14).fontColor($r('sys.color.font_secondary'))
        .width('100%').textAlign(TextAlign.Center)
    }
  }

  @Builder
  private campus() {
    Tabs({ index: this.currentTab, controller: this.tabs, barPosition: BarPosition.End }) {
      TabContent() {
        this.home()
      }.tabBar(tabStyle($r('app.string.campus_home'), $r('sys.symbol.house'), $r('sys.symbol.house_fill')))
      TabContent() {
        Stack() {
          ForEach([this.data.mobileSession], (session: MobileJwSession) => {
            LessonPage({ embedded: true, active: this.currentTab === CampusTab.Schedule })
          }, (session: MobileJwSession) => session.userCode + ':' + session.loginAt)
        }.width('100%').height('100%')
      }.tabBar(tabStyle($r('app.string.campus_tab_schedule'), $r('sys.symbol.calendar'), $r('sys.symbol.calendar_fill')))
      TabContent() {
        this.study()
      }.tabBar(tabStyle($r('app.string.campus_tab_study'), $r('sys.symbol.graduationcap'),
        $r('sys.symbol.graduationcap_fill')))
      TabContent() {
        SecondClassHomePage({
          embedded: true, active: this.currentTab === CampusTab.Activities, squareRevision: this.squareRevision
        })
      }.tabBar(tabStyle($r('app.string.campus_tab_activities'), $r('sys.symbol.person_2'), $r('sys.symbol.person_2_fill')))
      TabContent() {
        this.account()
      }.tabBar(tabStyle($r('app.string.campus_tab_account'), $r('sys.symbol.person'), $r('sys.symbol.person_fill')))
    }
    .onChange((index: number) => {
      this.currentTab = index
    })
    .scrollable(false)
    .barMode(BarMode.Fixed)
    .barOverlap(true)
    .barHeight(TAB_HEIGHT)
    .barFloatingStyle({ barBottomMargin: pageEndOffset(TAB_MARGIN), systemMaterial: floatingMaterial() })
    .attributeModifier(pageBodyMod)
    .width('100%')
    .backgroundColor($r('app.color.start_window_background'))
  }

  build() {
    WithTheme({ theme: austTheme }) {
      Stack({ alignContent: Alignment.Top }) {
        // 仅底色向上延伸，让导航和交互控件按系统安全区布局。
        Column()
          .width('100%').height('100%')
          .backgroundColor($r('app.color.start_window_background'))
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
          .hitTestBehavior(HitTestMode.None)
        if (windowsUtil.isPC) {
          DecorBar().zIndex(2)
        }
        if (canIUse('SystemCapability.UIDesign.HDSComponent.Core')) {
          HdsNavigation(indexPathStack) {
            this.campus()
          }
          .onNavigationModeChange((mode) => this.onModeChange(mode))
          .navBarWidth(450)
          .navBarWidthRange({ minWidth: 360, maxWidth: 680 })
          .hideTitleBar(true)
          .padding({ top: windowsUtil.isPC ? windowsUtil.windowTopRect : 0 })
          .height('100%').width('100%')
        } else {
          Navigation(indexPathStack) {
            this.campus()
          }
          .onNavigationModeChange((mode) => this.onModeChange(mode))
          .navBarWidth(450)
          .navBarWidthRange([360, 680])
          .hideTitleBar(true)
          .padding({ top: windowsUtil.isPC ? windowsUtil.windowTopRect : 0 })
          .height('100%').width('100%')
        }
      }
    }
  }
}

@ComponentV2
struct Dashboard {
  @Event onSchedule: () => void
  @Param now: number = 0
  @Param owner: string = ''
  @Local private data: UserData = userData
  @Local private classes: LessonItemCard[] = []
  @Local private exams: ExamItem[] = []
  @Local private week: number = 0
  @Local private synced: boolean = false
  @Local private examsSynced: boolean = false
  @Local private loading: boolean = false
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
    Stack({ alignContent: Alignment.TopStart }) {
      SchoolSeal(true)
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.calendar')).fontSize(18).fontColor([Color.White])
          Text(MillisecondsToDate(this.now) + '  ' + getCurrentWeekdayText(this.getUIContext().getHostContext(), this.now))
            .fontSize(15).fontColor(Color.White).layoutWeight(1)
          if (this.loading) {
            LoadingProgress().size({ width: 18, height: 18 }).color(Color.White)
          } else if (!this.synced && this.schedule) {
            Text($r('app.string.home_saved')).fontSize(13).fontColor(Color.White)
          } else {
            Text(this.weekLabel()).fontSize(14).fontColor(Color.White)
          }
        }.width('100%').opacity(0.88)
        if (this.classes.length > 0) {
          Text(this.classLabel()).fontSize(15).fontColor(Color.White)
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
        if (this.schedule) {
          AgendaAction({ label: $r('app.string.home_open_schedule'), onOpen: () => this.onSchedule() })
        } else if (!this.loading) {
          AgendaAction({ label: $r('app.string.retry'), onOpen: () => this.refresh() })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding(22)
    }
    .width('100%')
    .attributeModifier(agendaMod)
  }

  @Builder
  examRow() {
    Row({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.calendar_badge_clock')).fontSize(24).fontColor([$r('app.color.main_color')])
      Column({ space: 5 }) {
        Text($r('app.string.home_next_exam')).fontSize(17).fontWeight(FontWeight.Medium)
        Text(this.exams[0].subject)
          .fontSize(18).fontWeight(FontWeight.Bold).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.exams[0].date + '   ' + this.exams[0].time + '   ' + this.exams[0].local)
          .fontSize(14).opacity(0.76)
        if (!this.examsSynced && !this.loading) {
          Text($r('app.string.home_saved')).fontSize(13).opacity(0.65)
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
  laterClasses() {
    Column({ space: 12 }) {
      Text($r('app.string.campus_later')).fontSize(18).fontWeight(FontWeight.Bold)
      ForEach(this.classes.slice(1), (lesson: LessonItemCard) => {
        Divider()
        Row({ space: 12 }) {
          Text(lesson.startTime).fontWeight(FontWeight.Medium).fontColor($r('app.color.main_color'))
          Column({ space: 4 }) {
            Text(lesson.name).fontSize(17).fontWeight(FontWeight.Medium)
            Text(lesson.classroom).fontSize(14).fontColor($r('sys.color.font_secondary'))
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%')
      })
    }
    .width('100%').alignItems(HorizontalAlign.Start).padding(16)
    .attributeModifier(listCardMod)
    .onClick(() => this.onSchedule())
  }

  build() {
    Column({ space: 16 }) {
      this.agenda()
      if (!this.loading && (!this.synced || !this.examsSynced)) {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.wifi_slash')).fontSize(18).fontColor([$r('app.color.text_color')])
          Text($r('app.string.home_offline')).fontSize(14).layoutWeight(1)
          Button($r('app.string.retry')).height(36).onClick(() => this.refresh())
        }.width('100%')
      }
      if (this.classes.length > 1) {
        this.laterClasses()
      }
      if (this.exams.length > 0) {
        this.examRow()
      }
    }.width('100%').transition(riseIn())
  }
}
