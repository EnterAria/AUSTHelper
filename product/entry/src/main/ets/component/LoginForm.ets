import { listCardMod, pageBodyMod, pageEndOffset, primaryGlass } from './LightStyles'
import { pageStartOffset } from './PageDestination'

@ObservedV2
export class LoginFormData {
  @Trace account: string
  @Trace password: string = ''
  @Trace loginKey: string = ''
  @Trace autoLogin: boolean
  @Trace isLoading: boolean = false
  @Trace error: ResourceStr = ''

  constructor(account: string, autoLogin: boolean) {
    this.account = account
    this.autoLogin = autoLogin
  }

  begin(): boolean {
    if (this.isLoading) {
      return false
    }
    if (!this.account.trim() || !this.password) {
      this.error = $r('app.string.login_fill')
      return false
    }
    this.isLoading = true
    this.error = ''
    return true
  }
}

@ComponentV2
export struct LoginForm {
  @Param @Require form: LoginFormData
  @Param @Require heading: ResourceStr
  @Param @Require hint: Resource
  @Param accountHint: Resource = $r('app.string.account')
  @Param requestKey: boolean = false
  @Event onSubmit: () => void

  build() {
    Scroll() {
      Column({ space: 20 }) {
        Row({ space: 14 }) {
          Image($r('app.media.app_icon'))
            .size({ width: 62, height: 62 })
            .objectFit(ImageFit.Contain)
            .draggable(false)
            .backgroundColor(Color.White)
            .borderRadius(31)
            .padding(3)
            .accessibilityLevel('no')
          Column({ space: 5 }) {
            Text(this.heading)
              .fontSize(23)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_color'))
            Text(this.hint).fontSize(14).fontColor($r('sys.color.font_secondary'))
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.width('100%').padding({ top: 12, bottom: 8 })

        Column({ space: 12 }) {
          TextInput({ placeholder: this.accountHint, text: this.form.account })
            .enableAutoFill(false)
            .accessibilityText($r('app.string.account'))
            .height(50)
            .borderRadius(14)
            .backgroundColor($r('app.color.start_window_background'))
            .enterKeyType(EnterKeyType.Next)
            .onSubmit(() => this.getUIContext().getFocusController().requestFocus('loginPassword'))
            .onChange((value: string) => {
              this.form.account = value
              this.form.error = ''
            })
          TextInput({ placeholder: $r('app.string.password'), text: this.form.password })
            .id('loginPassword')
            .type(InputType.Password)
            .enableAutoFill(false)
            .height(50)
            .borderRadius(14)
            .backgroundColor($r('app.color.start_window_background'))
            .enterKeyType(this.requestKey ? EnterKeyType.Next : EnterKeyType.Done)
            .onSubmit(() => {
              if (this.requestKey) {
                this.getUIContext().getFocusController().requestFocus('loginKey')
              } else {
                this.onSubmit()
              }
            })
            .onChange((value: string) => {
              this.form.password = value
              this.form.error = ''
            })
          if (this.requestKey) {
            TextInput({ placeholder: $r('app.string.login_key'), text: this.form.loginKey })
              .id('loginKey')
              .type(InputType.Password)
              .enableAutoFill(false)
              .height(50)
              .borderRadius(14)
              .backgroundColor($r('app.color.start_window_background'))
              .enterKeyType(EnterKeyType.Done)
              .onSubmit(() => this.onSubmit())
              .onChange((value: string) => {
                this.form.loginKey = value
                this.form.error = ''
              })
          }
          Row({ space: 10 }) {
            Text($r('app.string.auto_login')).layoutWeight(1).fontSize(16).fontWeight(FontWeight.Medium)
            Toggle({ type: ToggleType.Switch, isOn: this.form.autoLogin })
              .selectedColor($r('app.color.main_color'))
              .accessibilityText($r('app.string.auto_login'))
              .onChange((value: boolean) => {
                this.form.autoLogin = value
              })
          }.width('100%').margin({ top: 4 })
          Text(this.requestKey ? $r('app.string.login_key_hint') : $r('app.string.login_auto_tip'))
            .fontSize(13).fontColor($r('sys.color.font_secondary'))
          if (this.form.error !== '') {
            Text(this.form.error).fontColor($r('sys.color.warning')).fontSize(14)
          }
        }
        .enabled(!this.form.isLoading)
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .attributeModifier(listCardMod)
        .padding(20)

        Button({ type: ButtonType.Capsule }) {
          Row({ space: 8 }) {
            if (this.form.isLoading) {
              LoadingProgress().size({ width: 20, height: 20 }).color($r('app.color.main_color'))
            }
            Text(this.form.isLoading ? $r('app.string.attempting_to_log_in') : $r('app.string.login'))
              .fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.main_color'))
          }
        }
        .attributeModifier(primaryGlass)
        .enabled(!this.form.isLoading)
        .width('65%').constraintSize({ minWidth: 156, maxWidth: 240 })
        .height(48)
        .onClick(() => this.onSubmit())
      }
      .constraintSize({ maxWidth: 520 })
      .width('100%')
      .padding({ top: pageStartOffset(), left: 20, right: 20 })
    }
    .align(Alignment.Top)
    .width('100%')
    .attributeModifier(pageBodyMod)
    .contentEndOffset(pageEndOffset())
    .scrollBar(BarState.Off)
  }
}
