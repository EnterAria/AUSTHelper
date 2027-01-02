import { ScAchievementDetail, ScAchievementTag, ScTranscriptItem, ScUserInfo, scClient, userData } from 'core'
import { AvatarState, avatarState } from '../util/Avatar'
import { formatScHours } from '../util/SecondClassShare'
import { indexPathStack } from '../util/ShareData'
import { agendaMod, controlMaterial, listCardMod, pageEndOffset } from './LightStyles'
import { pageStartOffset } from './PageDestination'
import { SchoolSeal } from './SchoolSeal'
import { ScLoading } from './SecondClassLoading'

// 成绩单沿用概览已加载的同一份数据，下拉刷新会同时更新两页。
@ObservedV2
export class ScReport {
  @Trace achievement: ScAchievementDetail | undefined = undefined
  @Trace credits: Map<string, ScTranscriptItem> = new Map<string, ScTranscriptItem>()
  @Trace loading: boolean = false
  @Trace failed: boolean = false

  async reload(): Promise<void> {
    if (this.loading) {
      return
    }
    this.loading = true
    this.failed = false
    const session = scClient.session
    try {
      const results = await Promise.all([scClient.getAchievement(), scClient.getTranscript()])
      if (session !== scClient.session || !scClient.hasSession()) {
        this.achievement = undefined
        this.credits = new Map<string, ScTranscriptItem>()
        this.failed = true
        return
      }
      if (results[0]) {
        this.achievement = results[0]
      }
      if (results[1]) {
        const credits = new Map<string, ScTranscriptItem>()
        for (const entry of results[1]) {
          if (!credits.has(entry.classifyName)) {
            credits.set(entry.classifyName, entry)
          }
        }
        this.credits = credits
      }
      this.failed = !results[0] || !results[1]
    } catch {
      this.failed = true
    } finally {
      this.loading = false
    }
  }
}

@ComponentV2
export struct ScRecord {
  @Param report: ScReport = new ScReport()
  @Param active: boolean = true
  @Param detailed: boolean = false
  @Param bottomSpacing: number = 16
  @Event onSessionChange: () => void = () => {}
  @Local private avatar: AvatarState = avatarState
  @Local private refreshing: boolean = false

  aboutToAppear(): void {
    this.loadWhenVisible()
  }

  @Monitor('active')
  private loadWhenVisible(): void {
    if (this.active && !this.report.achievement && !this.report.failed) {
      this.reload()
    }
  }

  private async reload(): Promise<void> {
    await this.report.reload()
    this.refreshing = false
    if (!scClient.hasSession()) {
      this.onSessionChange()
    }
  }

  @Computed
  get progressSummary(): ResourceStr {
    const goals = this.report.achievement?.tags.filter((tag: ScAchievementTag) => tag.minHours > 0) ?? []
    const completed = goals.filter((tag: ScAchievementTag) => tag.hours >= tag.minHours)
    return goals.length ? $r('app.string.second_class_completed', completed.length, goals.length) : ''
  }

  @Builder
  private metric(value: number, label: Resource) {
    Column({ space: 3 }) {
      Text(formatScHours(value))
        .fontSize(28).maxFontSize(28).minFontSize(17).maxLines(1)
        .fontColor(Color.White).fontWeight(FontWeight.Bold)
      Text(label).fontSize(13).fontColor(Color.White).opacity(0.88).textAlign(TextAlign.Center)
    }.layoutWeight(1)
  }

  @Builder
  private identity(user: ScUserInfo) {
    Row({ space: 12 }) {
      if (this.avatar.photo && user.code && user.code === userData.mobileSession.userCode) {
        Image(this.avatar.photo)
          .size({ width: 46, height: 46 }).borderRadius(23).objectFit(ImageFit.Cover).draggable(false)
      } else if (user.avatar.trim()) {
        Image(user.avatar)
          .size({ width: 46, height: 46 }).borderRadius(23).objectFit(ImageFit.Cover).draggable(false)
      }
      Column({ space: 4 }) {
        Text(user.name || $r('app.string.second_classroom'))
          .fontSize(21).fontWeight(FontWeight.Bold).fontColor(Color.White)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.detailed) {
          Text() {
            Span($r('app.string.student_id'))
            Span('  ' + user.code)
          }.fontSize(14).fontColor(Color.White)
        }
        Text([user.collegeName, user.majorName].filter((part: string) => !!part).join(' · '))
          .fontSize(13).fontColor(Color.White).opacity(0.9)
          .maxLines(this.detailed ? 3 : 1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (user.className || user.grade) {
          Text([user.className, user.grade].filter((part: string) => !!part).join(' · '))
            .fontSize(13).fontColor(Color.White).opacity(0.9)
            .maxLines(this.detailed ? 2 : 1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%')
  }

  @Builder
  private summary(user: ScUserInfo) {
    Stack({ alignContent: Alignment.End }) {
      SchoolSeal()
      Column({ space: 18 }) {
        this.identity(user)
        Row({ space: 8 }) {
          this.metric(user.hours, $r('app.string.second_class_total_hours'))
          this.metric(user.credit, $r('app.string.second_class_credit'))
          this.metric(user.score, $r('app.string.second_class_score'))
        }.width('100%')
      }.padding(20).width('100%')
    }.width('100%').attributeModifier(agendaMod)
  }

  @Builder
  private heading() {
    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text($r('app.string.second_class_classify_progress'))
          .fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_color'))
        if (this.progressSummary) {
          Text(this.progressSummary).fontSize(13).fontColor($r('sys.color.font_secondary'))
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      if (!this.detailed) {
        Button({ type: ButtonType.Capsule }) {
          Row({ space: 5 }) {
            Text($r('app.string.second_class_score_report'))
              .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.main_color'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([$r('app.color.main_color')])
          }
        }
        .buttonStyle(ButtonStyleMode.NORMAL)
        .systemMaterial(controlMaterial())
        .padding({ left: 14, right: 12 })
        .constraintSize({ maxWidth: '50%', minHeight: 38 })
        .onClick(() => indexPathStack.pushPathByName('secondClassScorePage', this.report))
      }
    }.width('100%')
  }

  @Builder
  private category(tag: ScAchievementTag, credit: ScTranscriptItem | undefined) {
    Column({ space: 8 }) {
      Row({ space: 12 }) {
        Text(tag.name)
          .fontSize(15).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_color'))
          .layoutWeight(1)
        Text() {
          Span(formatScHours(tag.hours)).fontColor($r('app.color.main_color')).fontWeight(FontWeight.Medium)
          if (tag.minHours > 0) {
            Span(' / ' + formatScHours(tag.minHours))
          }
          Span(' ')
          Span($r('app.string.second_class_hours'))
        }.fontSize(13).fontColor($r('sys.color.font_secondary'))
      }.width('100%')
      if (tag.minHours > 0) {
        Progress({ value: Math.min(tag.hours, tag.minHours), total: tag.minHours })
          .style({ strokeWidth: 7, strokeRadius: 4 })
          .color($r('app.color.main_color'))
          .backgroundColor($r('app.color.list_item_color'))
          .width('100%')
      }
      if (this.detailed) {
        Row({ space: 10 }) {
          if (credit) {
            Text() {
              Span($r('app.string.second_class_credit'))
              Span('  ' + formatScHours(credit.rtScore))
              if (credit.minScore > 0) {
                Span(' / ' + formatScHours(credit.minScore))
              }
            }.fontSize(13).fontColor($r('sys.color.font_secondary'))
          }
          Blank()
          if (tag.minHours > 0) {
            Text(tag.hours >= tag.minHours ?
              $r('app.string.second_class_qualified') : $r('app.string.second_class_not_qualified'))
              .fontSize(13)
              .fontColor(tag.hours >= tag.minHours ? $r('app.color.main_color') : $r('sys.color.font_secondary'))
          }
        }.width('100%')
      }
    }.width('100%')
  }

  @Builder
  private categories(achievement: ScAchievementDetail) {
    Column({ space: 18 }) {
      this.heading()
      if (!achievement.tags.length) {
        Text($r('app.string.second_class_no_record')).fontSize(15).fontColor($r('sys.color.font_secondary'))
      }
      Repeat<ScAchievementTag>(achievement.tags)
        .each((row: RepeatItem<ScAchievementTag>) => {
          this.category(row.item, this.report.credits.get(row.item.name))
        })
        .key((tag: ScAchievementTag, index: number) => tag.name + '|' + index)
    }
    .width('100%').padding(18).attributeModifier(listCardMod)
  }

  @Builder
  private records() {
    Refresh({ refreshing: this.refreshing }) {
      List({ space: 14 }) {
        if (this.report.achievement) {
          ListItem() {
            this.summary(this.report.achievement.user)
          }
          ListItem() {
            this.categories(this.report.achievement)
          }
        }
        if (this.report.failed) {
          ListItem() {
            Row({ space: 16 }) {
              Text($r('app.string.acquisition_failed')).fontSize(15)
              Button($r('app.string.retry')).fontColor($r('app.color.main_color'))
                .buttonStyle(ButtonStyleMode.NORMAL)
                .systemMaterial(controlMaterial())
                .onClick(() => this.reload())
            }.width('100%').justifyContent(FlexAlign.Center).padding(12)
          }
        }
        if (this.detailed) {
          ListItem() {
            Text($r('app.string.second_class_score_note'))
              .width('100%').textAlign(TextAlign.Center)
              .fontSize(13).fontColor($r('sys.color.font_secondary')).padding(8)
          }
        }
      }
      .width('100%').height('100%')
      .padding({ left: 16, right: 16 })
      .contentStartOffset(pageStartOffset())
      .contentEndOffset(pageEndOffset(this.bottomSpacing))
      .scrollBar(BarState.Off)
    }
    .height('100%').width('100%')
    .onRefreshing(() => {
      this.refreshing = true
      this.reload()
    })
  }

  build() {
    if (this.report.loading && !this.report.achievement) {
      ScLoading({ bottomSpacing: this.bottomSpacing })
    } else {
      this.records()
    }
  }
}
