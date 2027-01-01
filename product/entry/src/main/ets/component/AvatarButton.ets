import { AvatarState, avatarState } from '../util/Avatar'

@ComponentV2
export struct AvatarButton {
  @Param compact: boolean = false
  @Local private avatar: AvatarState = avatarState

  private actions(): MenuElement[] {
    const items: MenuElement[] = [
      { value: $r('app.string.avatar_choose'), action: () => this.avatar.update(false) }
    ]
    if (this.avatar.photo) {
      items.push({ value: $r('app.string.avatar_reset'), action: () => this.avatar.update(true) })
    }
    return items
  }

  build() {
    Button({ type: this.compact ? ButtonType.Circle : ButtonType.Normal }) {
      Row({ space: 12 }) {
        Stack() {
          if (this.avatar.photo) {
            Image(this.avatar.photo)
              .objectFit(ImageFit.Cover)
              .draggable(false)
              .width('100%')
              .height('100%')
          } else {
            SymbolGlyph($r('sys.symbol.person'))
              .fontSize(this.compact ? 30 : 24)
              .fontColor([$r('app.color.main_color')])
          }
        }
        .width(this.compact ? 60 : 44)
        .aspectRatio(1)
        .backgroundColor($r('app.color.brand_tint'))
        .borderRadius('50%')
        .clip(true)
        if (!this.compact) {
          Text($r('app.string.avatar_change'))
            .layoutWeight(1)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_color'))
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(20)
            .fontColor([$r('sys.color.font_secondary')])
        }
      }.width('100%')
    }
    .width(this.compact ? 60 : '100%')
    .height(this.compact ? 60 : 72)
    .padding(this.compact ? 0 : 15)
    .backgroundColor(this.compact ? Color.Transparent : $r('app.color.card_back_color'))
    .borderRadius(this.compact ? 30 : $r('sys.float.ohos_id_corner_radius_default_l'))
    .accessibilityText($r('app.string.avatar_change'))
    .enabled(!this.avatar.busy)
    .bindMenu(this.actions())
  }
}
