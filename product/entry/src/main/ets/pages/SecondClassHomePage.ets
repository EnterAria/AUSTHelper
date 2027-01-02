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
  @Local private mine: boolean = false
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
    this.mine = false
    this.activityRevision++
  }

  @Monitor('squareRevision')
  private showSquare(): void {
    this.mine = false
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
    return ACTION_HEIGHT + SCOPE_HEIGHT + (this.mine ? this.myFilters.height : this.squareFilters.height)
  }

  @Builder
  private scope(label: Resource, mine: boolean) {
    Button(label)
      .fontSize(15)
      .height(38)
      .layoutWeight(1)
      .buttonStyle(ButtonStyleMode.NORMAL)
      .fontColor(this.mine === mine ? Color.White : $r('app.color.text_color'))
      .backgroundColor(this.mine === mine ? $r('app.color.agenda_surface') : Color.Transparent)
      .systemMaterial(controlMaterial(this.mine === mine))
      .onClick(() => {
        this.mine = mine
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
        this.scope($r('app.string.second_class_square'), false)
        this.scope($r('app.string.second_class_my_activities'), true)
      }.height(SCOPE_HEIGHT).width('100%').padding({ left: 18, right: 18 })
      if (this.mine) {
        ActivityFilterBar({ filters: this.myFilters })
      } else {
        ActivityFilterBar({ filters: this.squareFilters })
      }
    }.width('100%').height(this.headerHeight)
  }

  @Builder
  private activities(filters: ActivityFilters) {
    ScActivityTab({
      filters: filters,
      active: this.active && this.mine === filters.mine,
      revision: this.activityRevision,
      headingHeight: ACTION_HEIGHT + SCOPE_HEIGHT + filters.height,
      bottomSpacing: this.embedded ? TAB_CLEARANCE : 16,
      onOpen: (item: ScActivityItem) => this.openDetail(item)
    })
    .visibility(this.mine === filters.mine ? Visibility.Visible : Visibility.None)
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
          this.activities(this.squareFilters)
          this.activities(this.myFilters)
        }
      }.width('100%').attributeModifier(pageBodyMod)
    }
  }
}
