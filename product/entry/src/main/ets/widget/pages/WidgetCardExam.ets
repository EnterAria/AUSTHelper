import { ExamItem } from 'core'

@Entry
@Component
struct WidgetCard {
  @LocalStorageProp('formID') @Watch('onUpdate') formID: string = ''
  @LocalStorageProp('todayList') todayList: ExamItem[] = []
  @LocalStorageProp('dateText') dateText: string = ''
  @LocalStorageProp('autoUpdate') @Watch('onUpdate') autoUpdate: number = 0

  onUpdate() {
    postCardAction(this, {
      action: 'message',
      params: 'updateExam'
    });
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column({ space: 5 }) {
        Flex({ justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
          Text($r('app.string.exam_schedule')).fontSize(14).fontWeight(FontWeight.Bold)
          Text(this.dateText).fontSize(12).fontWeight(FontWeight.Medium).opacity(0.8)
        }

        if (this.todayList.length == 0) {
          Text($r('app.string.not_exam'))
            .textAlign(TextAlign.Center)
            .fontSize(15)
            .opacity(0.7)
            .layoutWeight(1)
            .width('100%')
        } else {
          List({ space: 10 }) {
            ForEach(this.todayList, (exam: ExamItem, index: number) => {
              ListItem() {
                Column({ space: 3 }) {
                  Text(exam.subject)
                    .fontSize(15)
                    .fontWeight(index === 0 ? FontWeight.Bold : FontWeight.Medium)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${exam.date} ${exam.time}`)
                    .fontSize(12)
                    .fontColor($r('app.color.main_color'))
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (exam.local) {
                    Text(exam.local)
                      .fontSize(12)
                      .opacity(0.8)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }.alignItems(HorizontalAlign.Start)
              }
            }, (item: ExamItem, index: number) => `${index}:${item.subject}:${item.date}:${item.time}:${item.local}`)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .divider({
            strokeWidth: 1,
            color: $r('app.color.list_item_color'),
            startMargin: 2,
            endMargin: 2
          })
        }

      }.alignItems(HorizontalAlign.Start).size({ width: '100%', height: '100%' })

      Image($r('app.media.app_icon')).size({ width: '80%', height: '80%' }).offset({ x: '25%', y: '25%' }).opacity(0.1)
    }.size({ width: '100%', height: '100%' }).padding(10)
    .backgroundColor($r('app.color.start_window_background'))

    .onClick(() => {
      this.autoUpdate = Date.now()
    })

  }
}
