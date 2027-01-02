import { CampusHeading, CAMPUS_TITLE_HEIGHT, campusTopInset } from './CampusLayout'
import {
  HdsNavDestination, HdsNavigationMenuItemOptions, hdsMaterial,
  ScrollEffectType, TitleBarStyleOptions
} from '@kit.UIDesignKit'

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

@ComponentV2
struct StandardHeader {
  @Param topOffset: number = CAMPUS_TITLE_HEIGHT
  @BuilderParam content: () => void

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .margin({ top: this.topOffset })
    .backgroundColor($r('app.color.start_window_background'))
  }
}

@ComponentV2
export struct PageDestination {
  @Param embedded: boolean = false
  @Param @Require title: ResourceStr
  @Param menus: NavigationMenuItem[] = []
  @Param header: PageHeader | undefined = undefined
  @Event onShown: () => void = () => {}
  @Event onHidden: () => void = () => {}
  @Event onReady: (context: NavDestinationContext) => void = () => {}
  @BuilderParam body: () => void

  private menuItems(): HdsNavigationMenuItemOptions[] {
    return this.menus.map((item: NavigationMenuItem): HdsNavigationMenuItemOptions => {
      return {
        content: {
          label: item.value,
          icon: item.symbolIcon ?? item.icon,
          isEnabled: item.isEnabled ?? true,
          action: item.action
        }
      }
    })
  }

  build() {
    if (this.embedded) {
      Stack({ alignContent: Alignment.Top }) {
        this.body()
        Column() {
          CampusHeading({ title: this.title, menus: this.menus })
          if (this.header) {
            StandardHeader({ content: this.header.builder, topOffset: 0 }).height(this.header.height)
          }
        }
        .width('100%')
        .backgroundColor($r('app.color.start_window_background'))
      }.width('100%').height('100%')
    } else if (canIUse('SystemCapability.UIDesign.HDSComponent.Core')) {
      HdsNavDestination() {
        this.body()
      }
      .titleBar({
        avoidLayoutSafeArea: true,
        content: {
          title: { mainTitle: this.title },
          menu: { value: this.menuItems() },
          bottomBuilder: this.header ? { builder: this.header.builder, height: this.header.height } : undefined
        },
        style: immersiveTitleStyle(this.header !== undefined)
      })
      .onShown(() => this.onShown())
      .onHidden(() => this.onHidden())
      .onReady((context: NavDestinationContext) => this.onReady(context))
      .backgroundColor($r('app.color.start_window_background'))
      .expandSafeArea([SafeAreaType.SYSTEM])
    } else {
      NavDestination() {
        Stack({ alignContent: Alignment.Top }) {
          this.body()
          if (this.header) {
            StandardHeader({ content: this.header.builder }).height(this.header.height)
          }
        }.width('100%').height('100%')
      }
      .title(this.title, { barStyle: BarStyle.STACK, backgroundColor: $r('app.color.start_window_background') })
      .menus(this.menus)
      .onShown(() => this.onShown())
      .onHidden(() => this.onHidden())
      .onReady((context: NavDestinationContext) => this.onReady(context))
      .backgroundColor($r('app.color.start_window_background'))
      .expandSafeArea([SafeAreaType.SYSTEM])
    }
  }
}
