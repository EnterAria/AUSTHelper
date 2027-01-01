import lazy { picker, fileIo } from "@kit.CoreFileKit"
import lazy { BusinessError } from '@kit.BasicServicesKit';
import lazy { Context } from "@kit.AbilityKit";
import { dateGetTime, LazyForEachList } from "./Tools";
import { hilog } from '@kit.PerformanceAnalysisKit';

export interface AustLogLine {
  time: number
  isError: boolean
  tag: string
  text: string
}

@ObservedV2
class AustLoggerScroller{
  scroller: ListScroller = new ListScroller()
}

export const austLoggerScroller = new AustLoggerScroller()

@ObservedV2
export class AustLogger{
  @Trace logs: AustLogLine[] = []
  @Trace lazyLogs: LazyForEachList<AustLogLine> = new LazyForEachList([])
  private tag: string = 'testTAG'

  setTag(tag: string){
    this.tag = tag
  }

  addLog(tag: string = '', text: string = '', error: boolean = false) {
    const log: AustLogLine = { time: Date.now(), isError: error, tag: tag, text: text }
    this.logs.push(log)
    this.lazyLogs.addData(log)
    austLoggerScroller.scroller.scrollEdge(Edge.Bottom)
    if (error) {
      hilog.error(0x0000, this.tag, `[%{public}s] %{public}s`, tag, text);
    } else {
      hilog.info(0x0000, this.tag, `[%{public}s] %{public}s`, tag, text);
    }
  }

  clearLog(){
    this.logs = []
    this.lazyLogs.clearData()
    this.addLog('AustLogger', 'logs cleared.')
  }

  exportLog(title: string, context: Context){
    try {
      let saverOption = new picker.DocumentSaveOptions()
      saverOption.newFileNames =
        [title + '_log_' + dateGetTime(Date.now(), true, true).replace(/[.: ]/g, '_') +
          '.log']
      let saver = new picker.DocumentViewPicker(context)
      saver.save(saverOption, (err: BusinessError, documentSaveResult: string[]) => {
        if (!err) {
          try {
            let file = fileIo.openSync(documentSaveResult[0], fileIo.OpenMode.READ_WRITE)
            let text = ''
            this.logs.forEach((log)=>{
              text += `[${log.isError? 'ERROR': 'INFO'}][${dateGetTime(log.time, true, false)}][${log.tag}]${log.text}` + '\n'
            })
            fileIo.writeSync(file.fd, text)
            fileIo.closeSync(file)
          }catch{
          }
        }
      })
    }catch{}
  }
}

export const austLogger = new AustLogger()
