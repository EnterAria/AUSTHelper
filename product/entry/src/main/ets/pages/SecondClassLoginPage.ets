import { scClient } from 'core';
import { indexPathStack } from '../util/ShareData';
import { showToast } from '../util/ToolsUtil';
import { LoginForm, LoginFormData } from '../component/LoginForm'
import { PageDestination } from '../component/PageDestination'

@Builder
export function secondClassLoginPageBuilder() {
  SecondClassLoginPage()
}

@ComponentV2
struct SecondClassLoginPage {
  @Local private form: LoginFormData = new LoginFormData(scClient.session.account, scClient.session.autoLogin)
  private active: boolean = true

  aboutToDisappear(): void {
    this.active = false
    this.form.password = ''
    if (this.form.isLoading) {
      scClient.cancelLogin()
    }
  }

  private async doLogin(): Promise<void> {
    if (!this.form.begin()) {
      return
    }
    const account = this.form.account.trim()
    try {
      const loggedIn = await scClient.login(account, this.form.password, this.form.autoLogin)
      if (!this.active) {
        return
      }
      if (loggedIn) {
        if (this.form.autoLogin && !scClient.session.autoLogin) {
          showToast($r('app.string.login_save_failed'))
        }
        this.form.password = ''
        this.form.isLoading = false
        indexPathStack.pop(true)
      } else {
        this.form.error = $r('app.string.login_error')
      }
    } catch {
      if (this.active) {
        this.form.error = $r('app.string.login_error')
      }
    } finally {
      this.form.isLoading = false
    }
  }

  build() {
    PageDestination({ title: $r('app.string.second_class_login_title') }) {
      LoginForm({
        form: this.form,
        heading: $r('app.string.second_classroom'),
        hint: $r('app.string.second_class_login_tip'),
        accountHint: $r('app.string.second_class_account_hint'),
        onSubmit: () => this.doLogin()
      })
    }
  }
}
