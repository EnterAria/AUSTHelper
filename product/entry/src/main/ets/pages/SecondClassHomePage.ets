import { SymbolGlyphModifier } from '@kit.ArkUI'
import { ScActivityItem, scClient, SecondClassClient } from 'core'
import { indexPathStack } from '../util/ShareData'
import { ScActivityRoute } from '../util/SecondClassShare'
import { PageDestination } from '../component/PageDestination'
import { controlMaterial, pageBodyMod } from '../component/LightStyles'
import { CampusRow, CampusTint, TAB_CLEARANCE } from '../component/CampusLayout'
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
    return ACTION_HEIGHT + SCOPE_HEIGHT + (this.mine && this.loggedIn ? this.myFilters.height : this.squareFilters.height)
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
          title: this.loggedIn ? $r('app.string.campus_hours_record') : $r('app.string.second_class_login_title'),
          symbol: this.loggedIn ? $r('sys.symbol.medal') : $r('sys.symbol.person_2_fill'),
          tint: this.loggedIn ? CampusTint.Amber : CampusTint.Blue,
          onOpen: () => openSecondClass('secondClassScorePage')
        })
      }
      .height(ACTION_HEIGHT).backgroundColor($r('app.color.card_back_color')).borderRadius(22).clip(true)
      .margin({ left: 18, right: 18 })
      Row({ space: 6 }) {
        if (this.loggedIn) {
          this.scope($r('app.string.second_class_square'), false)
          this.scope($r('app.string.second_class_my_activities'), true)
        } else {
          Text($r('app.string.second_class_square')).fontSize(20).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_color'))
        }
      }.height(SCOPE_HEIGHT).width('100%').padding({ left: 18, right: 18 })
      if (this.mine && this.loggedIn) {
        ActivityFilterBar({ filters: this.myFilters })
      } else {
        ActivityFilterBar({ filters: this.squareFilters })
      }
    }.width('100%').height(this.headerHeight)
  }

  @Builder
  private activities(filters: ActivityFilters, visible: boolean) {
    ScActivityTab({
      filters: filters,
      active: this.active && visible,
      revision: this.activityRevision,
      headingHeight: this.headerHeight,
      bottomSpacing: this.embedded ? TAB_CLEARANCE : 16,
      onOpen: (item: ScActivityItem) => this.openDetail(item)
    })
    .visibility(visible ? Visibility.Visible : Visibility.None)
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
      header: this.ready ? { builder: (): void => this.filterBar(), height: this.headerHeight } : undefined
    }) {
      Stack() {
        if (!this.ready) {
          ScLoading({ bottomSpacing: this.embedded ? TAB_CLEARANCE : 16 })
        } else {
          this.activities(this.squareFilters, !this.mine || !this.loggedIn)
          if (this.loggedIn) {
            this.activities(this.myFilters, this.mine)
          }
        }
      }.width('100%').attributeModifier(pageBodyMod)
    }
  }
}
