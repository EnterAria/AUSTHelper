import { network } from 'core'
import { preferencesUtil } from 'preference'
import { academicProgressShareData, indexNavigation, settingsData } from '../util/ShareData'
import { showToast } from '../util/ToolsUtil'
import { LoginForm, LoginFormData } from '../component/LoginForm'
import { PageDestination } from '../component/PageDestination'

@Builder
export function loginPageBuilder() {
  LoginPage()
}

@ComponentV2
struct LoginPage {
  @Local private form: LoginFormData = new LoginFormData(settingsData.account, settingsData.autoLogin)
  private active: boolean = true

  aboutToDisappear(): void {
    this.active = false
    this.form.password = ''
    this.form.loginKey = ''
    if (this.form.isLoading) {
      network.cancelLogin()
    }
  }

  private async doLogin(): Promise<void> {
    if (network.needsMobileJwKey() && !this.form.loginKey.trim()) {
      this.form.error = $r('app.string.login_key_hint')
      return
    }
    if (!this.form.begin()) {
      return
    }
    const account = this.form.account.trim()
    try {
      const ok = await network.loginMobileJw(account, this.form.password, this.form.autoLogin, this.form.loginKey)
      if (!this.active) {
        return
      }
      if (!ok) {
        this.form.error = $r('app.string.login_error')
        return
      }
      settingsData.account = account
      settingsData.autoLogin = preferencesUtil.getPreferencesValue('aust', 'autoLogin', false) as boolean
      if (this.form.autoLogin && !settingsData.autoLogin) {
        showToast($r('app.string.login_save_failed'))
      }
      academicProgressShareData.reset()
      this.form.password = ''
      this.form.isLoading = false
      indexNavigation.finishLoginChange(true)
    } catch {
      this.form.error = $r('app.string.login_error')
    } finally {
      this.form.isLoading = false
    }
  }

  build() {
    PageDestination({
      title: $r('app.string.home_login_title'),
      onReady: (context: NavDestinationContext) => {
        if (context.pathInfo.param === 'enableAutoLogin') {
          this.form.autoLogin = true
        }
      }
    }) {
      LoginForm({
        form: this.form,
        requestKey: network.needsMobileJwKey(),
        heading: $r('app.string.EntryAbility_label'),
        hint: $r('app.string.login_hint'),
        onSubmit: () => this.doLogin()
      })
    }
  }
}
