import { SymbolGlyphModifier } from '@kit.ArkUI'
import { AvatarState, avatarState } from '../util/Avatar'
import { windowsUtil } from '../util/WindowsUtil'
import { controlMaterial, pageEndOffset } from './LightStyles'

function accessibleLabel(ui: UIContext, label: ResourceStr): string {
  if (typeof label === 'string') {
    return label
  }
  return ui.getHostContext()?.resourceManager.getStringSync(label.id) ?? ''
}

export const TAB_HEIGHT = 58
export const TAB_MARGIN = 8
export const TAB_CLEARANCE = TAB_HEIGHT + TAB_MARGIN + 14
export const CAMPUS_TITLE_HEIGHT = 56

// PC 装饰栏和标准 Navigation 已在外层预留空间，HDS 仅让前景避让。
export function campusTopInset(): number {
  return !windowsUtil.isPC && canIUse('SystemCapability.UIDesign.HDSComponent.Core') ? windowsUtil.topInset : 0
}

export enum CampusTab {
  Home,
  Schedule,
  Study,
  Activities,
  Account
}

export enum CampusTint {
  Blue,
  Teal,
  Indigo,
  Amber
}

export function tabStyle(label: Resource, normal: Resource, active: Resource): BottomTabBarStyle {
  const ink = $r('sys.color.font_secondary')
  const blue = $r('app.color.main_color')
  return new BottomTabBarStyle({
    normal: new SymbolGlyphModifier(normal).fontSize(23).fontColor([ink]),
    selected: new SymbolGlyphModifier(active).fontSize(23).fontColor([blue])
  }, label).labelStyle({ selectedColor: blue, unselectedColor: ink })
}

@ComponentV2
export struct CampusHeading {
  @Param @Require title: ResourceStr
  @Param menus: NavigationMenuItem[] = []
  @Param showAccount: boolean = false
  @Event onAccount: () => void = () => {}
  @Local private avatar: AvatarState = avatarState

  build() {
    Row({ space: 4 }) {
      Text(this.title)
        .fontWeight(FontWeight.Bold)
        .minFontSize(18).maxFontSize(28).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor($r('app.color.text_color'))
        .layoutWeight(1)
      ForEach(this.menus, (item: NavigationMenuItem) => {
        Button({ type: ButtonType.Circle }) {
          if (item.symbolIcon) {
            SymbolGlyph().attributeModifier(item.symbolIcon).fontSize(20).fontColor([$r('app.color.text_color')])
          }
        }
        .width(40).height(40)
        .accessibilityText(accessibleLabel(this.getUIContext(), item.value))
        .buttonStyle(ButtonStyleMode.NORMAL)
        .systemMaterial(controlMaterial())
        .enabled(item.isEnabled ?? true)
        .onClick(() => item.action?.())
      }, (item: NavigationMenuItem) => JSON.stringify(item.value) + String(item.isEnabled))
      if (this.showAccount) {
        Button({ type: ButtonType.Circle }) {
          if (this.avatar.photo) {
            Image(this.avatar.photo).size({ width: 34, height: 34 }).borderRadius(17).objectFit(ImageFit.Cover)
          } else {
            SymbolGlyph($r('sys.symbol.person_crop_circle_fill')).fontSize(32).fontColor([$r('app.color.main_color')])
          }
        }
        .width(42).height(42)
        .buttonStyle(ButtonStyleMode.NORMAL)
        .systemMaterial(controlMaterial())
        .accessibilityText($r('app.string.campus_tab_account'))
        .onClick(() => this.onAccount())
      }
    }
    .padding({ left: 18, right: 16 })
    .constraintSize({ maxWidth: 796 })
    .width('100%')
    .height(CAMPUS_TITLE_HEIGHT)
    .margin({ top: campusTopInset() })
  }
}

@ComponentV2
export struct CampusPage {
  @Param @Require title: Resource
  @Param showAccount: boolean = false
  @Event onAccount: () => void = () => {}
  @BuilderParam content: () => void

  build() {
    Column() {
      CampusHeading({ title: this.title, showAccount: this.showAccount, onAccount: () => this.onAccount() })
      Scroll() {
        Column({ space: 20 }) {
          this.content()
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 18, right: 18, top: 10 })
        .constraintSize({ maxWidth: 796 })
        .width('100%')
      }
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .contentEndOffset(pageEndOffset(TAB_CLEARANCE))
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .layoutWeight(1)
    }.width('100%').height('100%')
  }
}

@ComponentV2
export struct CampusSection {
  @Param @Require title: Resource
  @Param action: Resource | undefined = undefined
  @Param scan: boolean = false
  @Event onAction: () => void = () => {}
  @BuilderParam content: () => void

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.title)
          .fontSize(20).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_color')).layoutWeight(1)
        if (this.action) {
          Button({ type: ButtonType.Capsule }) {
            Row({ space: 4 }) {
              if (this.scan) {
                SymbolGlyph($r('sys.symbol.qrcode')).fontSize(16).fontColor([$r('app.color.main_color')])
              }
              Text(this.action).fontSize(15).fontColor($r('app.color.main_color'))
              if (!this.scan) {
                SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(12).fontColor([$r('app.color.main_color')])
              }
            }
          }
          .padding({ left: 6, right: 2 })
          .constraintSize({ minHeight: 36 })
          .backgroundColor(Color.Transparent)
          .accessibilityText(this.action)
          .onClick(() => this.onAction())
        }
      }.width('100%')
      Column() {
        this.content()
      }.width('100%').backgroundColor($r('app.color.card_back_color')).borderRadius(22).clip(true)
    }.width('100%')
  }
}

@ComponentV2
export struct CampusIcon {
  @Param @Require symbol: Resource
  @Param tint: CampusTint = CampusTint.Blue
  @Param large: boolean = false

  private foreground(): Resource {
    switch (this.tint) {
      case CampusTint.Teal: return $r('app.color.campus_teal')
      case CampusTint.Indigo: return $r('app.color.accent_indigo')
      case CampusTint.Amber: return $r('app.color.campus_amber')
      default: return $r('app.color.campus_blue')
    }
  }

  private iconBackground(): Resource {
    switch (this.tint) {
      case CampusTint.Teal: return $r('app.color.teal_tint')
      case CampusTint.Indigo: return $r('app.color.indigo_tint')
      case CampusTint.Amber: return $r('app.color.amber_tint')
      default: return $r('app.color.brand_tint')
    }
  }

  build() {
    Stack() {
      SymbolGlyph(this.symbol).fontSize(this.large ? 24 : 20).fontColor([this.foreground()])
    }
    .size({ width: this.large ? 46 : 38, height: this.large ? 46 : 38 })
    .borderRadius(this.large ? 16 : 13)
    .backgroundColor(this.iconBackground())
    .accessibilityLevel('no')
  }
}

@ComponentV2
export struct CampusRow {
  @Param @Require title: ResourceStr
  @Param @Require symbol: Resource
  @Param tint: CampusTint = CampusTint.Blue
  @Param subtitle: string = ''
  @Param divider: boolean = false
  @Event onOpen: () => void

  build() {
    Column() {
      if (this.divider) {
        Divider().margin({ left: 66, right: 12 }).color($r('sys.color.comp_divider'))
      }
      Button({ type: ButtonType.Normal }) {
        Row({ space: 12 }) {
          CampusIcon({ symbol: this.symbol, tint: this.tint })
          Column({ space: 4 }) {
            Text(this.title).fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_color'))
            if (this.subtitle) {
              Text(this.subtitle).fontSize(14).fontColor($r('sys.color.font_secondary'))
            }
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(15).fontColor([$r('sys.color.font_tertiary')])
        }.width('100%')
      }
      .backgroundColor(Color.Transparent)
      .width('100%')
      .padding({ left: 16, right: 16, top: 13, bottom: 13 })
      .constraintSize({ minHeight: 64 })
      .accessibilityText(accessibleLabel(this.getUIContext(), this.title))
      .onClick(() => this.onOpen())
    }.width('100%')
  }
}
