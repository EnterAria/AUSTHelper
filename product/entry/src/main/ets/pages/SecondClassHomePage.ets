import { SymbolGlyphModifier } from '@kit.ArkUI'
import { ScActivityItem, scClient, SecondClassClient } from 'core'
import { indexPathStack } from '../util/ShareData'
import { ScActivityRoute } from '../util/SecondClassShare'
import { PageDestination } from '../component/PageDestination'
import { LoginPrompt } from '../component/LoginPrompt'
import { controlMaterial, pageBodyMod, pageEndOffset } from '../component/LightStyles'
import { CampusRow, CampusTint, CAMPUS_TITLE_HEIGHT, campusTopInset, TAB_CLEARANCE } from '../component/CampusLayout'
import { ActivityFilterBar, ActivityFilters } from '../component/SecondClassFilters'
import { ScActivityTab } from '../component/SecondClassActivities'
import { ScLoading } from '../component/SecondClassLoading'

const ACTION_HEIGHT = 64
const SCOPE_HEIGHT = 56

@Builder
export function secondClassPageBuilder() {
  SecondClassHomePage()
}

export function openSecondClass(page: string): void {
  if (scClient.hasSession()) {
    indexPathStack.pushPathByName(page, undefined)
  } else {
    indexPathStack.pushPathByName('secondClassLoginPage', true)
  }
}

@ComponentV2
export struct SecondClassHomePage {
  @Param embedded: boolean = false
  @Param active: boolean = true
  @Param squareRevision: number = 0
  @Local private client: SecondClassClient = scClient
  @Local private squareFilters: ActivityFilters = new ActivityFilters(false)
  @Local private myFilters: ActivityFilters = new ActivityFilters(true)
  @Local private workFilters: ActivityFilters = new ActivityFilters(true, true)
  @Local private selection: number = 0
  @Local private ready: boolean = false
  @Local private activityRevision: number = 0

  aboutToAppear(): void {
    this.restore()
  }

  private async restore(): Promise<void> {
    if (!this.client.hasSession()) {
      await this.client.restoreSession().catch(() => false)
    }
    this.ready = true
  }

  @Monitor('client.session', 'client.session.token')
  private sessionChanged(): void {
    this.selection = 0
    this.activityRevision++
  }

  @Monitor('squareRevision')
  private showSquare(): void {
    this.selection = 0
    this.squareFilters.reset()
  }

  private openDetail(item: ScActivityItem): void {
    const route = new ScActivityRoute(item.id, () => {
      this.activityRevision++
    })
    indexPathStack.pushPathByName('secondClassActivityDetail', route)
  }

  @Computed
  get loggedIn(): boolean {
    return this.client.session.hasToken()
  }

  @Computed
  get headerHeight(): number {
    const filters = this.selection === 2 ? this.workFilters : (this.selection === 1 ? this.myFilters : this.squareFilters)
    return ACTION_HEIGHT + SCOPE_HEIGHT + filters.height
  }

  @Builder
  private scope(label: Resource, tab: number) {
    Button(label)
      .fontSize(15)
      .height(38)
      .layoutWeight(1)
      .buttonStyle(ButtonStyleMode.NORMAL)
      .fontColor(this.selection === tab ? Color.White : $r('app.color.text_color'))
      .backgroundColor(this.selection === tab ? $r('app.color.agenda_surface') : Color.Transparent)
      .systemMaterial(controlMaterial(this.selection === tab))
      .onClick(() => {
        this.selection = tab
      })
  }

  @Builder
  private filterBar() {
    Column() {
      Column() {
        CampusRow({
          title: $r('app.string.campus_hours_record'), symbol: $r('sys.symbol.medal'),
          tint: CampusTint.Amber,
          onOpen: () => openSecondClass('secondClassScorePage')
        })
      }
      .height(ACTION_HEIGHT).backgroundColor($r('app.color.card_back_color')).borderRadius(22).clip(true)
      .margin({ left: 18, right: 18 })
      Row({ space: 6 }) {
        this.scope($r('app.string.second_class_square'), 0)
        this.scope($r('app.string.second_class_my_activities'), 1)
        this.scope($r('app.string.sc_pending_work'), 2)
      }.height(SCOPE_HEIGHT).width('100%').padding({ left: 18, right: 18 })
      if (this.selection === 1) {
        ActivityFilterBar({ filters: this.myFilters })
      } else if (this.selection === 0) {
        ActivityFilterBar({ filters: this.squareFilters })
      }
    }.width('100%').height(this.headerHeight)
  }

  @Builder
  private activities(filters: ActivityFilters, tab: number) {
    ScActivityTab({
      filters: filters,
      active: this.active && this.selection === tab,
      revision: this.activityRevision,
      headingHeight: ACTION_HEIGHT + SCOPE_HEIGHT + filters.height,
      bottomSpacing: this.embedded ? TAB_CLEARANCE : 16,
      onOpen: (item: ScActivityItem) => this.openDetail(item)
    })
    .visibility(this.selection === tab ? Visibility.Visible : Visibility.None)
  }

  build() {
    PageDestination({
      embedded: this.embedded,
      title: $r('app.string.second_classroom'),
      menus: [{
        value: $r('app.string.second_class_scan'),
        symbolIcon: new SymbolGlyphModifier($r('sys.symbol.qrcode')),
        action: () => openSecondClass('secondClassScan')
      }],
      header: this.ready && this.loggedIn ? { builder: (): void => this.filterBar(), height: this.headerHeight } : undefined
    }) {
      Stack() {
        if (!this.ready) {
          ScLoading({ bottomSpacing: this.embedded ? TAB_CLEARANCE : 16 })
        } else if (!this.loggedIn) {
          LoginPrompt({
            icon: $r('sys.symbol.person_2_fill'),
            title: $r('app.string.second_class_login_title'),
            message: $r('app.string.campus_activities_hint'),
            onLogin: () => indexPathStack.pushPathByName('secondClassLoginPage', true)
          })
          .padding({
            top: campusTopInset() + CAMPUS_TITLE_HEIGHT,
            bottom: pageEndOffset(this.embedded ? TAB_CLEARANCE : 16)
          })
        } else {
          this.activities(this.squareFilters, 0)
          this.activities(this.myFilters, 1)
          this.activities(this.workFilters, 2)
        }
      }.width('100%').attributeModifier(pageBodyMod)
    }
  }
}
