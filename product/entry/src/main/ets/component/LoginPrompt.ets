import { primaryGlass } from './LightStyles'

@ComponentV2
export struct LoginPrompt {
  @Param title: Resource = $r('app.string.home_login_title')
  @Param @Require icon: Resource
  @Param @Require message: Resource
  @Event onLogin: () => void

  build() {
    Column({ space: 16 }) {
      Stack() {
        SymbolGlyph(this.icon).fontSize(32).fontColor([$r('app.color.main_color')])
      }
      .size({ width: 72, height: 72 })
      .backgroundColor($r('app.color.brand_tint'))
      .borderRadius(24)
      .accessibilityLevel('no')
      Text(this.title)
        .fontSize(23).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_color'))
        .textAlign(TextAlign.Center)
      Text(this.message)
        .fontSize(16).fontColor($r('app.color.text_color'))
        .textAlign(TextAlign.Center).constraintSize({ maxWidth: 288 })
      Button($r('app.string.login'))
        .fontSize(16).attributeModifier(primaryGlass)
        .constraintSize({ minWidth: 168, minHeight: 48 })
        .onClick(() => this.onLogin())
    }
    .width('100%')
    .padding({ left: 20, right: 20 })
  }
}
