import { network, UserData, userData } from 'core'
import { copyText, setLanguage, showToast } from '../util/ToolsUtil'
import { webview } from '@kit.ArkWeb'
import { promptAction } from '@kit.ArkUI'
import { academicProgressShareData, indexNavigation, indexPathStack, SettingsData, settingsData } from '../util/ShareData'
import { PageDestination, pageStartOffset } from '../component/PageDestination'
import { preferencesUtil } from 'preference'
import { listCardMod, pageBodyMod, pageEndOffset } from '../component/LightStyles'
import { AvatarButton } from '../component/AvatarButton'

@Builder
export function settingsPageBuilder() {
  SettingsPage()
}

@ComponentV2
struct SettingsPage {
  @Local private data: UserData = userData
  @Local private settings: SettingsData = settingsData

  @Computed
  get hasStudentData(): boolean {
    return this.data.mobileLoggedIn || this.data.cookies.length > 0 || this.settings.autoLogin ||
      this.settings.account.length > 0 || !!this.data.userInfo.studentId
  }

  private signOut(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.logoff'),
      message: $r('app.string.logout_confirm'),
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {}
      },
      secondaryButton: {
        value: $r('app.string.logoff'),
        fontColor: $r('sys.color.warning'),
        action: () => {
          network.logoutMobileJw()
          academicProgressShareData.reset()
          this.settings.account = ''
          this.settings.autoLogin = false
          try {
            webview.WebCookieManager.clearAllCookiesSync()
          } catch {
            // 未启动网页组件时，本地教务会话已在上方清理。
          }
          indexNavigation.finishLoginChange(false)
          showToast($r('app.string.exited'))
        }
      }
    })
  }

  build() {
    PageDestination({ title: $r('app.string.settings') }) {
      List({ space: 10 }) {
        if (this.data.mobileLoggedIn && this.data.mobileSession.userCode) {
          ListItem() {
            AvatarButton()
          }
        }

        if (this.hasStudentData) {
          ListItem() {
            SettingsClickItem({
              symbol: $r('sys.symbol.person'),
              message: $r('app.string.login_edit'),
              onPress: () => indexPathStack.pushPathByName('loginPage', undefined)
            })
          }

          if (userData.cookies.length > 0) {
            ListItem() {
              SettingsClickItem({
                message: $r('app.string.export_cookies'),
                onPress: () => {
                  promptAction.showDialog({
                    title: $r('app.string.warming'),
                    message: $r('app.string.export_cookies_warming'),
                    buttons: [
                      {
                        text: $r('app.string.cancel'),
                        color: $r('app.color.main_color'),
                      },
                      {
                        text: $r('app.string.sure'),
                        color: $r('sys.color.warning')
                      }
                    ]
                  }).then((event) => {
                    if (event.index == 1) {
                      promptAction.showDialog({
                        title: 'Cookies',
                        message: userData.cookies,
                      })
                      copyText(userData.cookies)
                    }
                  })
                }
              })
            }
          }
        }

        ListItem() {
          if (this.settings.autoLogin) {
            SettingsToggleItem({
              symbol: $r('sys.symbol.person_shield_badge_checkered'),
              message: $r('app.string.auto_login'),
              checked: true,
              onChange: (enabled: boolean) => {
                if (!enabled) {
                  network.disableAutoLogin()
                  this.settings.autoLogin = false
                }
              }
            })
          } else {
            SettingsClickItem({
              symbol: $r('sys.symbol.person_shield_badge_checkered'),
              message: $r('app.string.auto_login'),
              onPress: () => indexPathStack.pushPathByName('loginPage', 'enableAutoLogin')
            })
          }
        }

        ListItem() {
          SettingsClickItem({
            symbol: $r('sys.symbol.doc_text'),
            message: $r('app.string.diagnostic_logs'),
            onPress: () => {
              indexPathStack.removeByName('logPage')
              indexPathStack.pushPathByName('logPage', true)
            }
          })
        }

        ListItem() {
          Column({ space: 6 }) {
            Text($r('app.string.crawler_base'))
              .fontSize(14)
              .opacity(0.7)
            TextInput({ placeholder: $r('app.string.crawler_base_placeholder'), text: settingsData.crawlerBase })
              .enableAutoFill(false)
              .onChange((text) => {
                const value = text.trim()
                settingsData.crawlerBase = value
                preferencesUtil.putPreferencesValue('aust', 'crawlerBase', value)
              })
            Text($r('app.string.crawler_base_tip'))
              .fontSize(12)
              .opacity(0.6)
          }.alignItems(HorizontalAlign.Start)
        }.width('100%')
        .attributeModifier(listCardMod)
        .padding(15)


        ListItem() {
          LanguagePicker()
        }
        if (this.hasStudentData) {
          ListItem() {
            Button($r('app.string.logoff'), { type: ButtonType.Normal })
              .fontColor($r('sys.color.warning'))
              .attributeModifier(listCardMod)
              .width('100%')
              .height(54)
              .onClick(() => this.signOut())
          }
        }
      }
      .attributeModifier(pageBodyMod)
      .margin({ left: 16, right: 16 })
      .contentStartOffset(pageStartOffset())
      .contentEndOffset(pageEndOffset())
      .scrollBar(BarState.Off)
    }
  }
}

@ComponentV2
export struct SettingsClickItem {
  @Param symbol: Resource | undefined = undefined
  @Param image: Resource | undefined = undefined
  @Param message: ResourceStr = ''
  @Param showArrow: boolean = true
  @Param isEnabled: boolean = true
  @Event onPress: () => void
  @Event onLongPress: () => void

  build() {
    Button({ type: ButtonType.Normal, stateEffect: true }) {

      Flex({ justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
        Row({ space: 10 }) {
          if (this.symbol) {
            SymbolGlyph(this.symbol)
              .fontSize(22)
              .fontColor([$r('sys.color.font')])
          }
          if (this.image) {
            Image(this.image)
              .size({ width: 25, height: 25 })
              .borderRadius(5)
              .draggable(false)
              .objectFit(ImageFit.Contain)
          }
          Text(this.message)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.MARQUEE })
            .layoutWeight(1)
        }.layoutWeight(1)

        if (this.showArrow) {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(22)
            .fontColor([$r('sys.color.font')])
            .margin(5)
            .fontWeight(FontWeight.Medium)
        }

      }.align(Alignment.Center)

    }
    .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.95 })
    .onClick(() => {
      this.onPress()
    })
    .gesture(LongPressGesture().onAction(() => {
      this.onLongPress()
    }))
    .attributeModifier(listCardMod)
    .height(55)
    .padding({
      right: 15,
      left: 15,
      top: 10,
      bottom: 10
    })
    .enabled(this.isEnabled)

  }
}

@ComponentV2
export struct SettingsMenuItem {
  @Param symbol: Resource | undefined = undefined
  @Param message: ResourceStr = ''
  @Param selected: number = 0
  @Local private currentSelected: number = this.selected
  @Param list: string[] = []
  @Local private select: SelectOption[] = []
  @Event onSelect: (index: number) => void

  aboutToAppear(): void {
    for (let text of this.list) {
      this.select.push({ value: text })
    }
  }

  build() {
    Row() {

      Flex({ justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
        Row({ space: 10 }) {
          SymbolGlyph(this.symbol)
            .fontSize(22)
            .fontColor([$r('sys.color.font')])

          Text(this.message)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.MARQUEE })
            .layoutWeight(1)
        }
        .layoutWeight(1)

        Select(this.select)
          .menuBackgroundColor($r('app.color.start_window_background'))
          .selectedOptionBgColor($r('app.color.list_item_color'))
          .selectedOptionFontColor($r('app.color.main_color'))
          .borderRadius(10)
          .backgroundColor($r('app.color.start_window_background'))
          .selected(this.currentSelected)
          .value(this.list[this.currentSelected])
          .selectedOptionFont({ weight: FontWeight.Medium })
          .onSelect((index: number, value: string) => {
            if (index != this.currentSelected) {
              this.onSelect(index)
            }
            this.currentSelected = index
          })
          .divider(null)
      }.align(Alignment.Center)
    }
    .attributeModifier(listCardMod)
    .height(65)
    .padding({
      right: 15,
      left: 10,
      top: 10,
      bottom: 10
    })
  }
}

@ComponentV2
export struct SettingsToggleItem {
  @Param symbol: Resource | undefined = undefined
  @Param symbol1: Resource | undefined = undefined
  @Param message: ResourceStr = ''
  @Param checked: boolean = false
  @Param isEnable: boolean = true
  @Param ensureMessage: ResourceStr | undefined = undefined
  @Event onChange: (checked: boolean) => void

  build() {
    Row() {
      Flex({ justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
        Row({ space: 10 }) {
          if (this.symbol) {
            SymbolGlyph(this.checked && this.symbol1 ? this.symbol1 : this.symbol)
              .fontSize(22)
              .fontColor([$r('sys.color.font')])
              .symbolEffect(new ReplaceSymbolEffect(EffectScope.WHOLE), Number(this.checked))
          }
          Text(this.message)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.MARQUEE })
            .layoutWeight(1)
        }.layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.checked })
          .enabled(this.isEnable)
          .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
          .onChange((checked: boolean) => {
            this.onChange(checked)
          })
          .selectedColor($r('app.color.main_color'))
          .width(45)
          .height(27);
      }

    }
    .attributeModifier(listCardMod)
    .height(55)
    .padding({
      right: 15,
      left: 15,
      top: 10,
      bottom: 10
    })
  }
}

@ComponentV2
export struct LanguagePicker {
  build() {
    SettingsMenuItem({
      symbol: $r('sys.symbol.AI_translate'),
      message: $r('app.string.language'),
      list: [getContext().resourceManager.getStringSync($r('app.string.auto').id), '简体中文', 'English',
        'Русский'],
      selected: settingsData.language,
      onSelect: (index: number) => {
        if (index != settingsData.language) {
          settingsData.language = index
          preferencesUtil.putPreferencesValue('aust', 'language', index)
          setLanguage(index)
        }
      }
    })
  }
}
