export class LazyForEachList<T> implements IDataSource {
  private datas: T[] = []
  private listeners: DataChangeListener[] = []

  constructor(datas: T[]) {
    this.datas = datas;
  }

  totalCount(): number {
    return this.datas.length
  }

  getData(index: number) {
    return this.datas[index]
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener)
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    let pos = this.listeners.indexOf(listener)
    if (pos > 0)
    {
      this.listeners.splice(pos, 1)
    }
  }


  addData(item: T) {
    this.datas.push(item)
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataAdd(this.datas.length - 1 )
    })
  }


  clearData() {
    this.datas = []
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataDelete(0)
    })
  }
}

export function dateGetTime(timestamp: number, time: boolean = true, date: boolean = true): string {
  try {
    let nowDate = new Date(timestamp);
    let year = nowDate.getFullYear();
    let month = String(nowDate.getMonth() + 1).padStart(2, '0');
    let day = String(nowDate.getDate()).padStart(2, '0');
    let hours = String(nowDate.getHours()).padStart(2, '0');
    let minutes = String(nowDate.getMinutes()).padStart(2, '0');
    let seconds = String(nowDate.getSeconds()).padStart(2, '0');


    if (time && date) {
      return `${year}.${month}.${day} ${hours}:${minutes}:${seconds}`
    } else if (!time && date) {
      return `${year}.${month}.${day}`
    } else if (time && !date) {
      return `${hours}:${minutes}:${seconds}`
    } else {
      return ''
    }

  } catch {
    return 'Unknown'
  }

}
