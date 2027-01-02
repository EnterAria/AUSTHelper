import { ScActivityItem, ScListResult, scClient } from 'core'
import { indexPathStack } from '../util/ShareData'
import { controlMaterial, pageEndOffset } from './LightStyles'
import { PAGE_START } from './PageDestination'
import { ActivityFilters } from './SecondClassFilters'
import { ScActivitySummary } from './ScActivitySummary'
import { ScLoading } from './SecondClassLoading'

const PAGE_SIZE = 10

function activityKey(item: ScActivityItem): string {
  return item.id || `${item.name}:${item.startTime}:${item.endTime}:${item.organizationName}`
}

// 两个页签独立保存筛选、页码和滚动位置。
@ComponentV2
export struct ScActivityTab {
  @Param @Require filters: ActivityFilters
  @Param @Require bottomSpacing: number
  @Param @Require headingHeight: number
  @Param active: boolean = false
  @Param revision: number = 0
  @Event onSessionChange: () => void = () => {}
  @Event onOpen: (item: ScActivityItem) => void = () => {}
  @Local private items: ScActivityItem[] = []
  @Local private loadingPage: number = 0
  @Local private failedPage: number = 0
  @Local private hasMore: boolean = false
  @Local private refreshing: boolean = false
  private pageNum: number = 0
  private request: number = 0
  private loadedRevision: number = -1

  aboutToAppear(): void {
    this.loadWhenVisible()
  }

  aboutToDisappear(): void {
    this.request++
  }

  @Monitor('active', 'revision')
  private loadWhenVisible(): void {
    if (this.active && this.loadedRevision !== this.revision) {
      this.loadedRevision = this.revision
      this.reload()
    }
  }

  @Monitor('filters.revision')
  private reload(): void {
    this.items = []
    this.hasMore = false
    this.pageNum = 0
    this.refreshing = false
    this.loadPage(1)
  }

  private loadMore(): void {
    if (this.active && this.hasMore && this.loadingPage === 0 && this.failedPage === 0) {
      this.loadPage(this.pageNum + 1)
    }
  }

  private async loadPage(page: number): Promise<void> {
    // 新查询可以抢占旧请求，只有最后一次请求能提交数据和结束加载状态。
    const id = ++this.request
    const session = scClient.session
    const loggedIn = scClient.hasSession()
    this.loadingPage = page
    this.failedPage = 0
    try {
      const result = this.filters.mine ?
        await scClient.getMyActivityList(this.filters.status(), page, PAGE_SIZE) :
        await scClient.getActivityList(this.filters.sortIndex + 1, this.filters.status(), this.filters.keyword,
          0, page, PAGE_SIZE)
      if (id !== this.request || this.loadedRevision !== this.revision ||
        (session !== scClient.session && (loggedIn || scClient.hasSession()))) {
        return
      }
      if (!result || result.pageNum !== page) {
        this.failedPage = page
        return
      }
      this.applyPage(result)
    } catch {
      if (id === this.request) {
        this.failedPage = page
      }
    } finally {
      if (id === this.request) {
        this.loadingPage = 0
        this.refreshing = false
        if (loggedIn !== scClient.hasSession()) {
          this.onSessionChange()
        }
      }
    }
  }

  private applyPage(result: ScListResult): void {
    const merged: ScActivityItem[] = result.pageNum === 1 ? [] : this.items.slice()
    const previousCount = merged.length
    const seen = new Set<string>(merged.map(activityKey))
    for (const item of result.list) {
      const key = activityKey(item)
      if (!seen.has(key)) {
        seen.add(key)
        merged.push(item)
      }
    }
    this.items = merged
    this.pageNum = result.pageNum
    // 翻页依据服务端页码和总数，防止跨页重复记录导致重复请求末页。
    const pageSize = result.pageSize || PAGE_SIZE
    this.hasMore = merged.length > previousCount && (result.total > 0 ?
      this.pageNum * pageSize < result.total : result.list.length === pageSize)
  }

  @Computed
  get filtered(): boolean {
    return this.filters.statusIndex > 0 || this.filters.keyword.length > 0
  }

  @Builder
  private retry() {
    Row({ space: 12 }) {
      Text($r('app.string.acquisition_failed')).fontSize(15)
      Button($r('app.string.retry'))
        .fontSize(15)
        .fontColor($r('app.color.main_color'))
        .buttonStyle(ButtonStyleMode.NORMAL)
        .systemMaterial(controlMaterial())
        .onClick(() => {
          if (this.failedPage > 0) {
            this.loadPage(this.failedPage)
          }
        })
    }
    .width('100%')
    .padding(12)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private emptyState() {
    Column({ space: 14 }) {
      if (this.failedPage === 1) {
        SymbolGlyph($r('sys.symbol.exclamationmark_circle')).fontSize(36).fontColor([$r('sys.color.icon_secondary')])
        this.retry()
        if (!scClient.hasSession()) {
          Button($r('app.string.second_class_login_title'))
            .onClick(() => indexPathStack.pushPathByName('secondClassLoginPage', true))
        }
      } else {
        SymbolGlyph(this.filtered ? $r('sys.symbol.magnifyingglass') : $r('sys.symbol.calendar'))
          .fontSize(38).fontColor([$r('sys.color.icon_secondary')])
        Text(this.filtered ? $r('app.string.second_class_no_match') : $r('app.string.second_class_no_activity'))
          .fontSize(16).fontColor($r('sys.color.font_secondary')).textAlign(TextAlign.Center)
        Button(this.filtered ? $r('app.string.second_class_reset') : $r('app.string.refresh'))
          .fontColor($r('app.color.main_color'))
          .buttonStyle(ButtonStyleMode.NORMAL)
          .systemMaterial(controlMaterial())
          .onClick(() => this.filters.reset())
      }
    }
    .width('100%')
    .padding({ top: 74, bottom: 32 })
  }

  @Builder
  private footer() {
    if (this.failedPage > 1) {
      this.retry()
    } else if (this.loadingPage > 1) {
      LoadingProgress().size({ width: 26, height: 26 }).margin(12)
    } else if (!this.hasMore) {
      Text($r('app.string.second_class_no_more'))
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
        .padding(12)
    }
  }

  @Builder
  private activities() {
    Refresh({ refreshing: this.refreshing }) {
      List({ space: 12 }) {
        if (!this.items.length) {
          ListItem() {
            this.emptyState()
          }
        } else {
          if (this.failedPage === 1) {
            ListItem() {
              this.retry()
            }
          }
          Repeat<ScActivityItem>(this.items)
            .each((row: RepeatItem<ScActivityItem>) => {
              ListItem() {
                ScActivitySummary({ activity: row.item })
              }
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.98 })
              .onClick(() => this.onOpen(row.item))
            })
            .key((item: ScActivityItem) => activityKey(item))
            .virtualScroll()

          ListItem() {
            Row() {
              this.footer()
            }.width('100%').justifyContent(FlexAlign.Center)
          }
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 16, right: 16 })
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)
      .contentStartOffset(PAGE_START + this.headingHeight)
      .contentEndOffset(pageEndOffset(this.bottomSpacing))
      .onReachEnd(() => this.loadMore())
    }
    .onRefreshing(() => {
      if (this.loadingPage !== 1) {
        this.refreshing = true
        this.loadPage(1)
      }
    })
    .height('100%')
    .width('100%')
  }

  build() {
    if (this.loadingPage === 1 && !this.items.length) {
      ScLoading({ filterHeight: this.headingHeight, bottomSpacing: this.bottomSpacing })
    } else {
      this.activities()
    }
  }
}
