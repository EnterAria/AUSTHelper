import { SymbolGlyphModifier } from '@kit.ArkUI'
import { ScActivityItem, scClient } from 'core'
import { showToast } from '../util/ToolsUtil'
import { indexPathStack } from '../util/ShareData'
import { ScActivityRoute } from '../util/SecondClassShare'
import { PageDestination } from '../component/PageDestination'
import { floatingMaterial, pageBodyMod, pageEndOffset } from '../component/LightStyles'
import { LoginPrompt } from '../component/LoginPrompt'
import { ActivityFilterBar, ActivityFilters } from '../component/SecondClassFilters'
import { ScActivityTab } from '../component/SecondClassActivities'
import { ScLoading } from '../component/SecondClassLoading'
import { ScRecord } from '../component/SecondClassRecord'

const TAB_HEIGHT = 56
const TAB_MARGIN = 8
const TAB_CLEARANCE = TAB_HEIGHT + TAB_MARGIN + 12

enum ScTab {
  Overview,
  Square,
  Mine
}

@Builder
export function secondClassPageBuilder() {
  SecondClassHomePage()
}

function tabStyle(label: Resource, normal: Resource, selected: Resource): BottomTabBarStyle {
  const ink = $r('app.color.text_color')
  const blue = $r('app.color.main_color')
  return new BottomTabBarStyle({
    normal: new SymbolGlyphModifier(normal).fontSize(24).fontColor([ink]),
    selected: new SymbolGlyphModifier(selected).fontSize(24).fontColor([blue])
  }, label).labelStyle({ selectedColor: blue, unselectedColor: ink })
}

@ComponentV2
struct SecondClassHomePage {
  @Local private squareFilters: ActivityFilters = new ActivityFilters(false)
  @Local private myFilters: ActivityFilters = new ActivityFilters(true)
  @Local private currentTab: number = ScTab.Overview
  @Local private ready: boolean = false
  @Local private loggedIn: boolean = false
  @Local private activityRevision: number = 0

  aboutToAppear(): void {
    this.restore()
  }

  private async restore(): Promise<void> {
    try {
      if (!scClient.hasSession()) {
        await scClient.restoreSession()
      }
    } catch {
      showToast($r('app.string.acquisition_failed'))
    } finally {
      this.loggedIn = scClient.hasSession()
      this.ready = true
    }
  }

  private syncSession(): void {
    const loggedIn = scClient.hasSession()
    if (this.ready && this.loggedIn !== loggedIn) {
      this.loggedIn = loggedIn
      this.activityRevision++
    }
  }

  private confirmLogout(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.second_class_logout'),
      message: $r('app.string.second_class_confirm_logout'),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: {
        value: $r('app.string.logoff'),
        fontColor: $r('sys.color.warning'),
        action: () => {
          scClient.logout()
          this.syncSession()
          showToast($r('app.string.second_class_logged_out'))
        }
      }
    })
  }

  private openDetail(item: ScActivityItem): void {
    const route = new ScActivityRoute(item.id, () => {
      this.activityRevision++
    })
    indexPathStack.pushPathByName('secondClassActivityDetail', route)
  }

  @Builder
  private tabContent(tab: ScTab) {
    if (!this.ready) {
      ScLoading({ bottomSpacing: TAB_CLEARANCE })
    } else if (!this.loggedIn && tab !== ScTab.Square) {
      LoginPrompt({
        icon: $r('sys.symbol.person'),
        message: $r('app.string.second_class_sign_in'),
        onLogin: () => indexPathStack.pushPathByName('secondClassLoginPage', true)
      })
      .padding({ bottom: pageEndOffset(TAB_CLEARANCE) })
    } else if (tab === ScTab.Overview) {
      ScRecord({
        active: this.currentTab === tab,
        bottomSpacing: TAB_CLEARANCE,
        onSessionChange: () => this.syncSession()
      })
    } else {
      ScActivityTab({
        filters: tab === ScTab.Mine ? this.myFilters : this.squareFilters,
        active: this.currentTab === tab,
        revision: this.activityRevision,
        bottomSpacing: TAB_CLEARANCE,
        onSessionChange: () => this.syncSession(),
        onOpen: (item: ScActivityItem) => this.openDetail(item)
      })
    }
  }

  @Builder
  private filterBar() {
    if (this.currentTab === ScTab.Square) {
      ActivityFilterBar({ filters: this.squareFilters })
    } else if (this.currentTab === ScTab.Mine && this.loggedIn) {
      ActivityFilterBar({ filters: this.myFilters })
    }
  }

  @Computed
  get visibleFilters(): ActivityFilters | undefined {
    if (this.ready && this.currentTab === ScTab.Square) {
      return this.squareFilters
    }
    return this.ready && this.currentTab === ScTab.Mine && this.loggedIn ? this.myFilters : undefined
  }

  build() {
    PageDestination({
      title: $r('app.string.second_classroom'),
      menus: this.currentTab === ScTab.Overview && this.loggedIn ? [{
        value: $r('app.string.second_class_logout'),
        symbolIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_right_and_square')),
        action: () => this.confirmLogout()
      }] : [],
      header: this.visibleFilters ?
        { builder: (): void => this.filterBar(), height: this.visibleFilters.height } : undefined,
      onShown: () => this.syncSession()
    }) {
      Tabs({ index: this.currentTab, barPosition: BarPosition.End }) {
        TabContent() {
          this.tabContent(ScTab.Overview)
        }
        .tabBar(tabStyle($r('app.string.second_class_overview'),
          $r('sys.symbol.square_grid_2x2'), $r('sys.symbol.square_fill_grid_2x2')))

        TabContent() {
          this.tabContent(ScTab.Square)
        }
        .tabBar(tabStyle($r('app.string.second_class_square'),
          $r('sys.symbol.compass_circle'), $r('sys.symbol.compass_circle_fill')))

        TabContent() {
          this.tabContent(ScTab.Mine)
        }
        .tabBar(tabStyle($r('app.string.second_class_my_activities'),
          $r('sys.symbol.person'), $r('sys.symbol.person_fill')))
      }
      .onChange((index: number) => {
        this.currentTab = index
      })
      .barMode(BarMode.Fixed)
      .barOverlap(true)
      .barHeight(TAB_HEIGHT)
      .barFloatingStyle({ barBottomMargin: pageEndOffset(TAB_MARGIN), systemMaterial: floatingMaterial() })
      .attributeModifier(pageBodyMod)
      .width('100%')
    }
  }
}
