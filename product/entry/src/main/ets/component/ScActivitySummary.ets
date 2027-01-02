import { ScActivityDetail, ScActivityItem } from 'core'
import { formatScHours, scEnrolled, scEnrollmentLabel, scStatusLabel, scTimeRange } from '../util/SecondClassShare'
import { listCardMod } from './LightStyles'

@ComponentV2
export struct ScActivitySummary {
  @Param @Require activity: ScActivityItem | ScActivityDetail
  @Param detailed: boolean = false

  @Builder
  private poster() {
    Stack() {
      SymbolGlyph($r('sys.symbol.calendar'))
        .fontSize(this.detailed ? 36 : 28)
        .fontColor([$r('app.color.main_color')])
      if (this.activity.logo.trim()) {
        Image(this.activity.logo)
          .width('100%').height('100%')
          .objectFit(ImageFit.Cover)
          .draggable(false)
      }
    }
    .size({ width: this.detailed ? 84 : 66, height: this.detailed ? 84 : 66 })
    .backgroundColor($r('app.color.brand_tint'))
    .borderRadius(14)
    .clip(true)
    .accessibilityLevel('no-hide-descendants')
  }

  @Builder
  private heading() {
    Row({ space: 14 }) {
      this.poster()
      Column({ space: 8 }) {
        Text(this.activity.name)
          .fontColor($r('app.color.text_color'))
          .fontSize(this.detailed ? 20 : 17)
          .fontWeight(FontWeight.Medium)
          .maxLines(this.detailed ? undefined : 2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 10 }) {
          if (this.activity.classifyName.trim()) {
            Text(this.activity.classifyName)
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          } else {
            Blank()
          }
          if (this.activity.hours > 0) {
            Text() {
              Span(formatScHours(this.activity.hours) + ' ')
              Span($r('app.string.second_class_hours'))
            }
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.main_color'))
          }
        }.width('100%')
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%')
  }

  @Builder
  private fact(icon: Resource, value: string, label: ResourceStr, emphasized: boolean) {
    Row({ space: 7 }) {
      if (value) {
        SymbolGlyph(icon).fontSize(15).fontColor([$r('sys.color.icon_secondary')])
          .accessibilityLevel('no')
        Text(value)
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      } else {
        Blank()
      }
      if (label) {
        Text(label)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(emphasized ? $r('app.color.main_color') : $r('sys.color.font_secondary'))
      }
    }.width('100%')
  }

  build() {
    Column({ space: 12 }) {
      this.heading()
      if (this.detailed) {
        Row({ space: 10 }) {
          Text(scStatusLabel(this.activity.status)).fontSize(14).fontColor($r('app.color.main_color'))
          if (scEnrolled(this.activity) && this.activity.cancelStatus === 0) {
            SymbolGlyph($r('sys.symbol.checkmark_circle')).fontSize(16).fontColor([$r('app.color.main_color')])
          }
          if (scEnrollmentLabel(this.activity)) {
            Text(scEnrollmentLabel(this.activity)).fontSize(14).fontColor($r('app.color.main_color'))
          }
        }.width('100%')
      } else {
        Column({ space: 6 }) {
          this.fact($r('sys.symbol.clock'), scTimeRange(this.activity.startTime, this.activity.endTime),
            scStatusLabel(this.activity.status), this.activity.status === 5 || this.activity.status === 7)
          if (this.activity.address || this.activity.organizationName || scEnrollmentLabel(this.activity) || this.activity.isPostHomework) {
            this.fact(this.activity.address ? $r('sys.symbol.local') : $r('sys.symbol.building'),
              this.activity.address.trim() || this.activity.organizationName,
              this.activity.isPostHomework ? $r('app.string.sc_work_posted') : scEnrollmentLabel(this.activity), true)
          }
        }.width('100%')
      }
    }
    .width('100%')
    .padding(16)
    .attributeModifier(listCardMod)
  }
}
