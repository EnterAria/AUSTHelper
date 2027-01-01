export interface LessonItemCard {
  name: string
  classroom: string
  startTime: string
  endTime: string
}

@Entry
@Component
struct WidgetCard {
  @LocalStorageProp('formID') @Watch('onUpdate') formID: string = ''
  @LocalStorageProp('todayList') todayList: LessonItemCard[] = []
  @LocalStorageProp('weekText') weekText: ResourceStr = $r('app.string.loading')
  @LocalStorageProp('autoUpdate') @Watch('onUpdate') autoUpdate: number = 0

  onUpdate() {
    postCardAction(this, {
      action: 'message',
      params: 'updateLesson'
    });
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column({ space: 5 }) {
        Text(this.weekText).fontSize(14).fontWeight(FontWeight.Bold)
        if (this.todayList.length == 0) {
          Stack() {
            Text($r('app.string.lesson_no_more_today'))
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .opacity(0.7)
              .textAlign(TextAlign.Center)
          }.layoutWeight(1).padding(10).width('100%')
        } else {
          List({ space: 10 }) {
            ForEach(this.todayList, (lesson: LessonItemCard) => {
              ListItem() {
                Column({ space: 1 }) {
                  Text(lesson.name)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${lesson.startTime} – ${lesson.endTime}`)
                    .fontSize(12)
                    .fontColor($r('app.color.main_color'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (lesson.classroom) {
                    Text(lesson.classroom)
                      .fontSize(12)
                      .opacity(0.8)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }.alignItems(HorizontalAlign.Start)
              }
            }, (lesson: LessonItemCard, index: number) =>
              `${index}|${lesson.startTime}|${lesson.endTime}|${lesson.name}|${lesson.classroom}`)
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
