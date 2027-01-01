import { austLogger, austLoggerScroller, AustLogLine } from "./AustLogger"
import { dateGetTime } from "./Tools"

@ComponentV2
export struct AustLoggerComponent {
  @Param topInset: number = 0
  @Param bottomInset: number = 0

  build() {
    List({ space: 5, scroller: austLoggerScroller.scroller }) {
      LazyForEach(austLogger.lazyLogs, (log: AustLogLine) => {
        AustLogLineItem({
          log: log,
        })
      }, (log: AustLogLine) => JSON.stringify(log))
    }
    .onAppear(() => {
      austLoggerScroller.scroller.scrollEdge(Edge.Bottom)
    })
    .scrollBar(BarState.Off)
    .width('100%')
    .alignListItem(ListItemAlign.Start)
    .contentStartOffset(this.topInset)
    .contentEndOffset(this.bottomInset)
    .height('100%')
    .chainAnimation(true)
  }
}

@ComponentV2
struct AustLogLineItem {
  @Param @Require log: AustLogLine
  @Local private isExpand: boolean = false

  build() {
    Text() {
      Span(`[${dateGetTime(this.log.time, true, false)}]`)
        .fontColor(this.log.isError ? $r('sys.color.warning') : $r('sys.color.font_secondary'))
      Span(`[${this.log.tag}]`).fontWeight(FontWeight.Medium)
      Span(this.log.text)
    }
    .maxLines(this.isExpand ? 9999 : 3)
    .fontColor(this.log.isError ? $r('sys.color.warning') : $r('sys.color.font'))
    .textAlign(TextAlign.Start)
    .fontSize(16)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .copyOption(CopyOptions.LocalDevice)
    .onClick(() => {
      animateToImmediately({ curve: Curve.Ease, duration: 300 }, () => this.isExpand = !this.isExpand)
    })
  }
}
