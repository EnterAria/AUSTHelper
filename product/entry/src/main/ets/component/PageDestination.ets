import { campusTopInset, CampusFrame, immersiveTitleStyle, PageHeader, StandardPage } from './CampusLayout'
import { HdsNavDestination, HdsNavigationMenuItemOptions } from '@kit.UIDesignKit'

export { pageStartOffset } from './CampusLayout'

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
      CampusFrame({ title: this.title, menus: this.menus, header: this.header }) {
        this.body()
      }
    // HDS 子页的 bottomBuilder 在短列表下可能收不到点击，交互式筛选栏由 StandardPage 置顶。
    } else if (!this.header && canIUse('SystemCapability.UIDesign.HDSComponent.Core')) {
      HdsNavDestination() {
        this.body()
      }
      .titleBar({
        avoidLayoutSafeArea: true,
        content: {
          title: { mainTitle: this.title },
          menu: { value: this.menuItems() }
        },
        style: immersiveTitleStyle()
      })
      .onShown(() => this.onShown())
      .onHidden(() => this.onHidden())
      .onReady((context: NavDestinationContext) => this.onReady(context))
      .backgroundColor($r('app.color.start_window_background'))
      .expandSafeArea([SafeAreaType.SYSTEM])
    } else {
      NavDestination() {
        // 系统标题栏避开状态栏，下面的滚动层延伸回屏幕顶部。
        StandardPage({
          header: this.header,
          body: (): void => this.body()
        }).margin({ top: -campusTopInset() })
      }
      .title(this.title, { barStyle: BarStyle.STACK, backgroundColor: Color.Transparent })
      .padding({ top: campusTopInset() })
      .menus(this.menus)
      .onShown(() => this.onShown())
      .onHidden(() => this.onHidden())
      .onReady((context: NavDestinationContext) => this.onReady(context))
      .backgroundColor($r('app.color.start_window_background'))
      .expandSafeArea([SafeAreaType.SYSTEM])
    }
  }
}
