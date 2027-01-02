import { ScActivityDetail, ScAttachment, ScAttendance, ScNotice, scClient } from 'core'
import { showToast } from '../util/ToolsUtil'
import { openScFile, ScActivityRoute, ScWorkRoute, scEnrolled, scEnrollmentLabel, scTimeRange } from '../util/SecondClassShare'
import { indexPathStack } from '../util/ShareData'
import { ScActivitySummary } from '../component/ScActivitySummary'
import { PageDestination, pageStartOffset } from '../component/PageDestination'
import { ScLoading } from '../component/SecondClassLoading'
import { controlMaterial, floatingMaterial, listCardMod, pageBodyMod, pageEndOffset } from '../component/LightStyles'

@Builder
export function secondClassActivityDetailBuilder() {
  SecondClassActivityDetailPage()
}

@ComponentV2
struct SecondClassActivityDetailPage {
  private route: ScActivityRoute | undefined = undefined
  private request: number = 0
  @Local private loading: boolean = true
  @Local private failed: boolean = false
  @Local private operating: boolean = false
  @Local private loggedIn: boolean = false
  @Local private detail: ScActivityDetail = new ScActivityDetail()
  @Local private showHistory: boolean = false
  @Local private showNotices: boolean = false
  @Local private attendance: ScAttendance[] = []
  @Local private notices: ScNotice[] = []
  @Local private historyLoading: boolean = false
  @Local private noticeLoading: boolean = false
  @Local private historyError: boolean = false
  @Local private noticeError: boolean = false
  @Local private hasMore: boolean = false
  private noticePage: number = 0
  private needsRefresh: boolean = false
  @Local private cancelDialogVisible: boolean = false
  @Local private cancelReason: string = ''

  aboutToDisappear(): void {
    this.request++
  }

  private canCancel(): boolean {
    return (this.detail.applyStatus === 1 || this.detail.applyStatus === 2) && this.detail.cancelStatus === 0 &&
      this.detail.signType !== 2 && (this.detail.status === 5 || this.detail.status === 6) &&
      this.detail.startTime - Date.now() >= 3600000
  }

  private canScan(): boolean {
    const ways = this.detail.signWay.split(',')
    return scEnrolled(this.detail) && this.detail.status >= 5 && this.detail.status <= 8 &&
      this.detail.attendanceType !== 4 && this.detail.signSwitch !== 0 && (ways.includes('1') || ways.includes('2'))
  }

  private enrollmentBlock(): ResourceStr {
    if (scEnrollmentLabel(this.detail)) {
      return scEnrollmentLabel(this.detail)
    }
    if (this.detail.status > 7) {
      return $r('app.string.second_class_status_finished')
    }
    if (this.detail.status === 4 || this.detail.enrollStartTime > Date.now()) {
      return $r('app.string.second_class_status_wait_enroll')
    }
    if (this.detail.status === 6 || this.detail.status === 7 ||
      (this.detail.enrollEndTime > 0 && Date.now() > this.detail.enrollEndTime)) {
      return $r('app.string.second_class_closed')
    }
    if (this.detail.peopleLimit > 0 && this.detail.enrollCount >= this.detail.peopleLimit) {
      return $r('app.string.second_class_full')
    }
    if (this.detail.status !== 5 || !this.detail.id || this.detail.materialsRequired) {
      return $r('app.string.second_class_unavailable')
    }
    return ''
  }

  private async reload(): Promise<void> {
    const id = ++this.request
    this.loggedIn = scClient.hasSession()
    this.loading = true
    this.failed = false
    this.needsRefresh = false
    this.showHistory = false
    this.showNotices = false
    this.attendance = []
    this.notices = []
    this.noticePage = 0
    this.historyLoading = false
    this.noticeLoading = false
    this.noticeError = false
    this.historyError = false
    this.hasMore = false
    try {
      const detail = this.route?.id ? await scClient.getActivityDetail(this.route.id) : undefined
      if (id !== this.request) {
        return
      }
      if (detail && detail.name) {
        this.detail = detail
      } else {
        this.failed = true
      }
    } catch {
      if (id === this.request) {
        this.failed = true
      }
    } finally {
      if (id === this.request) {
        this.loggedIn = scClient.hasSession()
        this.loading = false
      }
    }
  }

  private async updateEnrollment(cancel: boolean): Promise<void> {
    if (this.operating || !this.detail.id || (cancel ? !this.canCancel() : !!this.enrollmentBlock()) ||
      (cancel && scEnrolled(this.detail) && !this.cancelReason.trim())) {
      return
    }
    if (!scClient.hasSession()) {
      this.cancelDialogVisible = false
      this.login()
      return
    }
    const id = this.request
    this.operating = true
    try {
      const result = cancel ? await scClient.cancelEnrollActivity(this.detail.id, this.cancelReason.trim()) :
        await scClient.enrollActivity(this.detail.id)
      if (result.ok) {
        this.route?.onChanged()
      }
      if (id !== this.request) {
        return
      }
      if (result.ok) {
        this.cancelDialogVisible = false
        if (cancel) {
          showToast(scEnrolled(this.detail) ? $r('app.string.sc_cancel_sent') : $r('app.string.second_class_cancel_success'))
        } else {
          showToast($r('app.string.sc_enroll_sent'))
        }
        await this.reload()
      } else {
        this.loggedIn = scClient.hasSession()
        showToast(result.msg || $r('app.string.second_class_operate_fail'))
      }
    } catch {
      if (id === this.request) {
        showToast($r('app.string.second_class_operate_fail'))
      }
    } finally {
      this.operating = false
    }
  }

  private canOpenWork(): boolean {
    if (!this.loggedIn || !scEnrolled(this.detail)) {
      return false
    }
    if (this.detail.isPostHomework) {
      return this.detail.status > 5
    }
    return this.detail.status >= 7 && this.detail.status <= 9 && this.detail.isSubmitWork !== 2
  }

  private openWork(): void {
    const route = new ScWorkRoute(this.detail, () => {
      this.needsRefresh = true
      this.route?.onChanged()
    })
    indexPathStack.pushPathByName('secondClassWork', route)
  }

  private async history(): Promise<void> {
    if (this.historyLoading) {
      return
    }
    const id = this.request
    this.historyLoading = true
    this.historyError = false
    try {
      const data = await scClient.getAttendance(this.detail.id)
      if (id === this.request) {
        this.attendance = data
      }
    } catch {
      if (id === this.request) {
        this.historyError = true
      }
    } finally {
      if (id === this.request) {
        this.historyLoading = false
      }
    }
  }

  private async moreNotices(): Promise<void> {
    if (this.noticeLoading) {
      return
    }
    const id = this.request
    this.noticeLoading = true
    this.noticeError = false
    try {
      const result = await scClient.getNotices(this.detail.id, this.noticePage + 1)
      if (id === this.request) {
        this.notices = this.notices.concat(result.list)
        this.hasMore = result.more
        this.noticePage++
      }
    } catch {
      if (id === this.request) {
        this.noticeError = true
      }
    } finally {
      if (id === this.request) {
        this.noticeLoading = false
      }
    }
  }

  private workLabel(): Resource {
    if (this.detail.isPostHomework) {
      return $r('app.string.sc_work_posted')
    }
    if (this.detail.isSubmitWork === 2) {
      return $r('app.string.sc_work_none')
    }
    return this.detail.isSubmitWork === 1 ? $r('app.string.sc_work_required') : $r('app.string.sc_work_optional')
  }

  private attendanceLabel(): Resource {
    switch (this.detail.attendanceType) {
      case 1: return $r('app.string.sc_attend_both')
      case 2: return $r('app.string.sc_attend_in')
      case 3: return $r('app.string.sc_attend_out')
      default: return $r('app.string.sc_attend_none')
    }
  }

  private login(): void {
    indexPathStack.pushPathByName('secondClassLoginPage', true)
  }

  @Builder
  private info(icon: Resource, label: Resource, value: string) {
    if (value.trim()) {
      Row({ space: 12 }) {
        SymbolGlyph(icon).fontSize(19).fontColor([$r('app.color.main_color')])
          .accessibilityLevel('no').margin({ top: 1 })
        Column({ space: 4 }) {
          Text(label).fontSize(13).fontColor($r('sys.color.font_secondary'))
          Text(value).fontSize(15).fontColor($r('app.color.text_color'))
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.width('100%').alignItems(VerticalAlign.Top)
    }
  }

  @Builder
  private information() {
    Column({ space: 17 }) {
      this.info($r('sys.symbol.calendar'), $r('app.string.second_class_activity_time'),
        scTimeRange(this.detail.startTime, this.detail.endTime, true))
      this.info($r('sys.symbol.local'), $r('app.string.second_class_location'), this.detail.address)
      this.info($r('sys.symbol.clock'), $r('app.string.second_class_enroll_time'),
        scTimeRange(this.detail.enrollStartTime, this.detail.enrollEndTime, true))
      this.info($r('sys.symbol.person_2'), $r('app.string.second_class_signup_count'),
        this.detail.enrollCount.toString() + (this.detail.peopleLimit > 0 ? ' / ' + this.detail.peopleLimit : ''))
      this.info($r('sys.symbol.building'), $r('app.string.second_class_organizer'), this.detail.organizationName)
      this.info($r('sys.symbol.person'), $r('app.string.second_class_manager'),
        [this.detail.manager.name, this.detail.contact].filter((part: string) => !!part).join('  '))
    }.width('100%').padding(18).attributeModifier(listCardMod)
  }

  @Builder
  private propertyRow(title: Resource, label: Resource) {
    Row({ space: 10 }) {
      Text(title).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_color')).layoutWeight(1)
      Text(label).fontSize(14).fontColor($r('sys.color.font_secondary'))
    }.width('100%')
  }

  @Builder
  private toggle(label: Resource, visible: boolean, action: () => void) {
    Row({ space: 8 }) {
      Text(label).layoutWeight(1).fontSize(16).fontColor($r('app.color.main_color'))
      SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(15).fontColor([$r('sys.color.icon_secondary')])
        .rotate({ angle: visible ? 180 : 0 })
    }.width('100%').constraintSize({ minHeight: 40 }).onClick(action)
  }

  @Builder
  private tools() {
    Column({ space: 12 }) {
      if (this.detail.rejection) {
        Text(this.detail.rejection).fontSize(15).fontColor($r('sys.color.font_secondary'))
      }
      if (this.detail.materialsRequired && this.detail.applyStatus === 0 && this.detail.status === 5) {
        Text($r('app.string.sc_enroll_material')).fontSize(15).fontColor($r('app.color.main_color'))
          .onClick(() => openScFile('https://win.9xueqi.com/#/ActivityShow/' + this.detail.id))
      }
      this.propertyRow($r('app.string.sc_work'), this.workLabel())
      if (this.canOpenWork()) {
        Button(this.detail.isPostHomework ? $r('app.string.sc_work_view') : $r('app.string.sc_work_submit'))
          .width('100%').height(44)
          .buttonStyle(ButtonStyleMode.NORMAL)
          .fontColor($r('app.color.main_color'))
          .onClick(() => this.openWork())
      }
      if (this.detail.attendanceType > 0) {
        this.propertyRow($r('app.string.sc_attendance_kind'), this.attendanceLabel())
      }
      if (this.loggedIn && scEnrolled(this.detail) && this.detail.attendanceType !== 4) {
        this.toggle($r('app.string.sc_attendance_log'), this.showHistory, () => {
          this.showHistory = !this.showHistory
          if (this.showHistory) {
            this.history()
          }
        })
        if (this.showHistory) {
          if (this.historyLoading) {
            LoadingProgress().size({ width: 24, height: 24 })
          } else if (this.historyError) {
            Button($r('app.string.retry')).onClick(() => this.history())
          } else if (!this.attendance.length) {
            Text($r('app.string.sc_no_attendance')).fontColor($r('sys.color.font_secondary')).fontSize(14)
          } else {
            ForEach(this.attendance, (entry: ScAttendance) => {
              Row({ space: 8 }) {
                Text(entry.type === 1 ? $r('app.string.sc_attend_in') : $r('app.string.sc_attend_out')).fontSize(15)
                if (entry.isSupplement) {
                  Text($r('app.string.sc_attend_extra')).fontSize(13).fontColor($r('app.color.main_color'))
                }
                Blank()
                Text(scTimeRange(entry.signTime, 0, true)).fontSize(14).fontColor($r('sys.color.font_secondary'))
              }.width('100%')
            })
          }
        }
      }
      if (this.loggedIn) {
        this.toggle($r('app.string.sc_activity_notices'), this.showNotices, () => {
          this.showNotices = !this.showNotices
          if (this.showNotices && this.noticePage === 0) {
            this.moreNotices()
          }
        })
        if (this.showNotices) {
          ForEach(this.notices, (item: ScNotice) => {
            Column({ space: 5 }) {
              if (item.ctime > 0) {
                Text(scTimeRange(item.ctime, 0, true)).fontSize(13).fontColor($r('sys.color.font_secondary'))
              }
              Text(item.content).fontSize(15).fontColor($r('app.color.text_color')).copyOption(CopyOptions.LocalDevice)
            }.alignItems(HorizontalAlign.Start).width('100%')
          })
          if (this.noticeLoading) {
            LoadingProgress().size({ width: 24, height: 24 })
          } else if (this.noticeError || this.hasMore) {
            Button(this.noticeError ? $r('app.string.retry') : $r('app.string.sc_more'))
              .buttonStyle(ButtonStyleMode.NORMAL).onClick(() => this.moreNotices())
          } else if (!this.notices.length) {
            Text($r('app.string.sc_no_notices')).fontColor($r('sys.color.font_secondary')).fontSize(14)
          }
        }
      }
      if (this.detail.files.length) {
        Text($r('app.string.sc_activity_files')).fontSize(16).fontWeight(FontWeight.Medium)
        ForEach(this.detail.files, (file: ScAttachment) => {
          Text(file.name || $r('app.string.sc_work_attachment')).fontSize(15).fontColor($r('app.color.main_color'))
            .constraintSize({ minHeight: 40 }).onClick(() => openScFile(file.url))
        })
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(18).attributeModifier(listCardMod)
  }

  @Builder
  private cancelSheet() {
    Column({ space: 20 }) {
      Text(this.detail.name)
        .fontSize(16).fontColor($r('app.color.text_color')).fontWeight(FontWeight.Medium)
        .textAlign(TextAlign.Center).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (scEnrolled(this.detail)) {
        TextInput({ placeholder: $r('app.string.second_class_cancel_reason'), text: this.cancelReason })
          .height(46)
          .enableAutoFill(false)
          .enabled(!this.operating)
          .onChange((value: string) => {
            this.cancelReason = value
          })
      }
      Row({ space: 12 }) {
        Button($r('app.string.cancel'))
          .layoutWeight(1).height(44)
          .buttonStyle(ButtonStyleMode.NORMAL)
          .onClick(() => {
            this.cancelDialogVisible = false
          })
        Button($r('app.string.second_class_cancel_enroll'))
          .layoutWeight(1).height(44)
          .buttonStyle(ButtonStyleMode.NORMAL)
          .fontColor($r('app.color.activity_destructive'))
          .enabled(!scEnrolled(this.detail) || this.cancelReason.trim().length > 0)
          .onClick(() => this.updateEnrollment(true))
      }.width('100%').enabled(!this.operating)
    }.width('100%').padding({ left: 20, right: 20, top: 8, bottom: 24 })
  }

  private hasActions(): boolean {
    return !this.loggedIn || this.canCancel() || this.canScan() || !this.enrollmentBlock()
  }

  @Builder
  private actionBar() {
    Row({ space: 12 }) {
      if (!this.loggedIn) {
        Button($r('app.string.second_class_login_title'))
          .layoutWeight(1).height(48)
          .buttonStyle(ButtonStyleMode.NORMAL)
          .systemMaterial(controlMaterial())
          .fontColor($r('app.color.main_color'))
          .onClick(() => this.login())
      } else {
        if (this.canCancel()) {
          Button($r('app.string.second_class_cancel_enroll'))
            .layoutWeight(1).height(48)
            .buttonStyle(ButtonStyleMode.NORMAL)
            .systemMaterial(controlMaterial())
            .fontColor($r('app.color.activity_destructive'))
            .onClick(() => {
              this.cancelReason = ''
              this.cancelDialogVisible = true
            })
        }
        if (this.canScan()) {
          Button($r('app.string.second_class_scan'))
            .layoutWeight(1).height(48)
            .buttonStyle(ButtonStyleMode.NORMAL)
            .systemMaterial(controlMaterial())
            .fontColor($r('app.color.main_color'))
            .onClick(() => {
              this.needsRefresh = true
              indexPathStack.pushPathByName('secondClassScan', this.detail.id)
            })
        } else if (!this.enrollmentBlock()) {
          Button($r('app.string.second_class_enroll'))
            .layoutWeight(1).height(48)
            .buttonStyle(ButtonStyleMode.NORMAL)
            .systemMaterial(controlMaterial())
            .fontColor($r('app.color.main_color'))
            .onClick(() => {
              this.getUIContext().showAlertDialog({
                title: $r('app.string.second_class_enroll'),
                message: this.detail.name,
                primaryButton: { value: $r('app.string.cancel'), action: () => {} },
                secondaryButton: { value: $r('app.string.sure'), action: () => this.updateEnrollment(false) }
              })
            })
        }
      }
    }
    .enabled(!this.operating)
    .constraintSize({ maxWidth: 420 })
    .width('100%')
    .padding({ top: 12, left: 20, right: 20, bottom: pageEndOffset(12) })
    .bindSheet(this.cancelDialogVisible!!, this.cancelSheet(), {
      title: { title: $r('app.string.second_class_cancel_enroll') },
      height: SheetSize.FIT_CONTENT,
      systemMaterial: floatingMaterial()
    })
  }

  build() {
    PageDestination({
      title: $r('app.string.second_class_activity_detail'),
      onReady: (context: NavDestinationContext) => {
        const route = context.pathInfo.param as ScActivityRoute | undefined
        if (route instanceof ScActivityRoute) {
          this.route = route
        }
        this.reload()
      },
      onShown: () => {
        if (!this.loading && (this.needsRefresh || this.loggedIn !== scClient.hasSession())) {
          this.reload()
        }
      }
    }) {
      Stack() {
        if (this.loading) {
          ScLoading()
        } else if (this.failed) {
          Column({ space: 16 }) {
            Text($r('app.string.acquisition_failed')).fontSize(16)
            Button(this.loggedIn ? $r('app.string.retry') : $r('app.string.second_class_login_title'))
              .buttonStyle(ButtonStyleMode.NORMAL)
              .systemMaterial(controlMaterial())
              .fontColor($r('app.color.main_color'))
              .onClick(() => {
                if (this.loggedIn) {
                  this.reload()
                } else {
                  this.login()
                }
              })
          }
        } else {
          Column() {
            List({ space: 14 }) {
              ListItem() {
                ScActivitySummary({ activity: this.detail, detailed: true })
              }
              ListItem() {
                this.information()
              }
              ListItem() {
                this.tools()
              }
              if (this.detail.introduce.trim()) {
                ListItem() {
                  Column({ space: 10 }) {
                    Text($r('app.string.second_class_intro'))
                      .fontSize(17).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_color'))
                    Text(this.detail.introduce.trim()).fontSize(15).lineHeight(24)
                      .fontColor($r('app.color.text_color'))
                  }
                  .alignItems(HorizontalAlign.Start)
                  .width('100%')
                  .padding(18)
                  .attributeModifier(listCardMod)
                }
              }
            }
            .width('100%').layoutWeight(1).clip(true)
            .padding({ left: 16, right: 16 })
            .contentStartOffset(pageStartOffset())
            .contentEndOffset(this.hasActions() ? 16 : pageEndOffset(16))
            .scrollBar(BarState.Off)

            if (this.hasActions()) {
              Column() {
                this.actionBar()
              }.width('100%').backgroundColor($r('app.color.card_back_color'))
            }
          }.width('100%').height('100%')
        }
      }.width('100%').attributeModifier(pageBodyMod)
    }
  }
}
