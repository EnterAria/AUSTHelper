import { ScActivityDetail, scClient } from 'core'
import { showToast } from '../util/ToolsUtil'
import { ScActivityRoute, scEnrolled, scEnrollmentLabel, scTimeRange } from '../util/SecondClassShare'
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
  @Local private cancelDialogVisible: boolean = false
  @Local private cancelReason: string = ''

  aboutToDisappear(): void {
    this.request++
  }

  private canCancel(): boolean {
    return scEnrolled(this.detail) && this.detail.status >= 4 && this.detail.status <= 7
  }

  private canScan(): boolean {
    return scEnrolled(this.detail) && this.detail.status >= 5 && this.detail.status <= 8
  }

  private enrollmentBlock(): ResourceStr {
    if (scEnrolled(this.detail)) {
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
    if (this.detail.status !== 5 || !this.detail.id) {
      return $r('app.string.second_class_unavailable')
    }
    return ''
  }

  private async reload(): Promise<void> {
    const id = ++this.request
    this.loggedIn = scClient.hasSession()
    this.loading = true
    this.failed = false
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
    if (this.operating || !this.detail.id || (cancel ? !this.canCancel() : !!this.enrollmentBlock())) {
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
        showToast(cancel ? $r('app.string.second_class_cancel_success') : $r('app.string.second_class_enroll_success'))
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
  private cancelSheet() {
    Column({ space: 20 }) {
      Text(this.detail.name)
        .fontSize(16).fontColor($r('app.color.text_color')).fontWeight(FontWeight.Medium)
        .textAlign(TextAlign.Center).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      TextInput({ placeholder: $r('app.string.second_class_cancel_reason'), text: this.cancelReason })
        .height(46)
        .enableAutoFill(false)
        .enabled(!this.operating)
        .onChange((value: string) => {
          this.cancelReason = value
        })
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
          .fontColor($r('sys.color.warning'))
          .onClick(() => this.updateEnrollment(true))
      }.width('100%').enabled(!this.operating)
    }.width('100%').padding({ left: 20, right: 20, top: 8, bottom: 24 })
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
            .fontColor($r('sys.color.warning'))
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
            .onClick(() => indexPathStack.pushPathByName('secondClassScan', true))
        } else if (!this.canCancel()) {
          Button(this.enrollmentBlock() || $r('app.string.second_class_enroll'))
            .layoutWeight(1).height(48)
            .buttonStyle(ButtonStyleMode.NORMAL)
            .systemMaterial(controlMaterial())
            .fontColor(this.enrollmentBlock() ? $r('sys.color.font_secondary') : $r('app.color.main_color'))
            .enabled(!this.enrollmentBlock())
            .onClick(() => this.updateEnrollment(false))
        }
      }
    }
    .enabled(!this.operating)
    .constraintSize({ maxWidth: 420 })
    .width('100%')
    .padding({ left: 20, right: 20 })
    .margin({ bottom: pageEndOffset(12) })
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
        if (!this.loading && this.loggedIn !== scClient.hasSession()) {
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
          Stack({ alignContent: Alignment.Bottom }) {
            List({ space: 14 }) {
              ListItem() {
                ScActivitySummary({ activity: this.detail, detailed: true })
              }
              ListItem() {
                this.information()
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
            .width('100%').height('100%')
            .padding({ left: 16, right: 16 })
            .contentStartOffset(pageStartOffset())
            .contentEndOffset(pageEndOffset(80))
            .scrollBar(BarState.Off)

            this.actionBar()
          }.width('100%').height('100%')
        }
      }.width('100%').attributeModifier(pageBodyMod)
    }
  }
}
