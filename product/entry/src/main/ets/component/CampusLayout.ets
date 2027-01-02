import { HdsNavigation, HdsNavigationTitleMode, hdsMaterial, ScrollEffectType, TitleBarStyleOptions } from '@kit.UIDesignKit'
import { ColorMetrics, SymbolGlyphModifier } from '@kit.ArkUI'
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

// PC 装饰栏在外层预留空间，移动端仅让前景避让状态栏。
export function campusTopInset(): number {
  return windowsUtil.isPC ? 0 : windowsUtil.topInset
}

// 渐变止于首项的起始位置，留白随内容滚动，起滑时卡片立即进入渐变区。
const TITLE_GAP = 12

// 让首项避开状态栏，滚动视口仍然覆盖标题和状态栏背后。
export function pageStartOffset(): number {
  return campusTopInset() + CAMPUS_TITLE_HEIGHT + TITLE_GAP
}

export function immersiveTitleStyle(hasHeader: boolean = false): TitleBarStyleOptions {
  return {
    scrollEffectOpts: {
      enableScrollEffect: false,
      scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR
    },
    originalStyle: {
      backgroundStyle: {
        backgroundColor: $r('app.color.start_window_background'),
        maskExtraHeight: TITLE_GAP,
        // 抹去标题后的大号数字，保留滚动卡片的底色。
        blurRadius: hasHeader ? 80 : 72
      },
      contentStyle: {
        backIconStyle: { iconColor: $r('app.color.text_color') },
        menuStyle: { iconColor: $r('app.color.text_color') },
        titleStyle: { mainTitleColor: $r('app.color.text_color'), subTitleColor: $r('sys.color.font_secondary') }
      }
    },
    systemMaterialEffect: { materialType: hdsMaterial.MaterialType.IMMERSIVE }
  }
}

export interface PageHeader {
  builder: () => void
  height: number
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
struct CampusHeading {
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
  }
}

@ComponentV2
struct HeaderContent {
  @BuilderParam content: () => void

  build() {
    Column() {
      this.content()
    }.width('100%')
  }
}

// 标准导航没有 HDS 标题栏，在滚动层按实际视口高度计算渐变范围。
@ComponentV2
export struct StandardPage {
  @BuilderParam heading?: () => void
  @Param header: PageHeader | undefined = undefined
  @BuilderParam body: () => void
  @Local private viewportHeight: number = 0

  private transparentSurface(): ResourceColor {
    // 保持背景色的 RGB，避免透明黑色在浅色渐变中出现灰边。
    try {
      const surface = ColorMetrics.resourceColor($r('app.color.start_window_background'))
      return ColorMetrics.rgba(surface.red, surface.green, surface.blue, 0).color
    } catch {
      return Color.Transparent
    }
  }

  @Computed
  get maskHeight(): number {
    return pageStartOffset() + (this.header?.height ?? 0)
  }

  private blurOptions(): LinearGradientBlurOptions {
    const end = Math.min(0.99, this.maskHeight / Math.max(1, this.viewportHeight))
    return {
      direction: GradientDirection.Bottom,
      fractionStops: [[1, 0], [1, end * 0.8], [0, end], [0, 1]]
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        this.body()
      }
      .width('100%').height('100%')
      .backgroundColor($r('app.color.start_window_background'))
      .linearGradientBlur(64, this.blurOptions())
      .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
        this.viewportHeight = Number(size.height)
      })
      Column()
        .width('100%')
        .height(this.maskHeight)
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [[$r('app.color.start_window_background'), 0.8], [this.transparentSurface(), 1]]
        })
        .opacity(0.72)
        .hitTestBehavior(HitTestMode.None)
      Column() {
        if (this.heading) {
          this.heading()
        } else {
          Blank().height(CAMPUS_TITLE_HEIGHT)
        }
        if (this.header) {
          HeaderContent({ content: (): void => this.header?.builder() }).height(this.header.height)
        }
      }
      .width('100%')
      .padding({ top: campusTopInset() })
    }.width('100%').height('100%')
  }
}

@ComponentV2
export struct CampusFrame {
  @Param @Require title: ResourceStr
  @Param menus: NavigationMenuItem[] = []
  @Param header: PageHeader | undefined = undefined
  @Param showAccount: boolean = false
  @Event onAccount: () => void = () => {}
  @BuilderParam body: () => void

  @Builder
  private heading() {
    CampusHeading({
      title: this.title, menus: this.menus, showAccount: this.showAccount, onAccount: () => this.onAccount()
    })
  }

  build() {
    if (canIUse('SystemCapability.UIDesign.HDSComponent.Core')) {
      HdsNavigation() {
        this.body()
      }
      .mode(NavigationMode.Stack)
      .hideBackButton(true)
      .titleMode(HdsNavigationTitleMode.MINI)
      .titleBar({
        avoidLayoutSafeArea: true,
        content: {
          stackBuilder: () => this.heading(),
          bottomBuilder: this.header ? { builder: this.header.builder, height: this.header.height } : undefined
        },
        style: immersiveTitleStyle(this.header !== undefined)
      })
      .width('100%').height('100%')
    } else {
      StandardPage({
        heading: (): void => this.heading(),
        header: this.header,
        body: (): void => this.body()
      })
    }
  }
}

@ComponentV2
export struct CampusPage {
  @Param @Require title: Resource
  @Param showAccount: boolean = false
  @Event onAccount: () => void = () => {}
  @BuilderParam content: () => void

  build() {
    CampusFrame({ title: this.title, showAccount: this.showAccount, onAccount: () => this.onAccount() }) {
      Scroll() {
        Column({ space: 20 }) {
          this.content()
        }
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 18, right: 18 })
        .constraintSize({ maxWidth: 796 })
        .width('100%')
      }
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .contentStartOffset(pageStartOffset())
      .contentEndOffset(pageEndOffset(TAB_CLEARANCE))
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .height('100%')
    }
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
