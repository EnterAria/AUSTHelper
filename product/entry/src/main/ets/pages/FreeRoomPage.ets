import { computeRoomWindows } from 'libauststudy.so'
import { FreeRoomBuilding, FreeRoomFilterData, FreeRoomItem, LessonTimeItem, network } from 'core'
import {
  controlMaterial, floatingMaterial, listCardMod, pageBodyMod, pageEndOffset, riseIn, secondaryGlass
} from '../component/LightStyles'
import { PageDestination, pageStartOffset } from '../component/PageDestination'
import { globalContext } from '../entryability/EntryAbility'

const ROOM_SEARCH_HEIGHT = 56

interface AvailableRoom {
  id: string
  name: string
  location: string
  details: string
  freeUntil: string
}

interface RoomDay {
  date: string
  weekday: string
}

function formatRoomDate(date: Date): string {
  const month = (date.getMonth() + 1).toString().padStart(2, '0')
  const day = date.getDate().toString().padStart(2, '0')
  return `${date.getFullYear()}-${month}-${day}`
}

function createRoomDays(today: Date): RoomDay[] {
  const weekdays = globalContext.resourceManager.getStringSync($r('app.string.weekday_string').id).split('/')
  const days: RoomDay[] = []
  const date = new Date(today.getFullYear(), today.getMonth(), today.getDate())
  for (let i = 0; i < 7; i++) {
    days.push({ date: formatRoomDate(date), weekday: weekdays[(date.getDay() + 6) % 7] })
    date.setDate(date.getDate() + 1)
  }
  return days
}

function getRoomTime(value: string): string {
  const match = /^(\d{1,2}):(\d{2})/.exec(value)
  return match ? match[1].padStart(2, '0') + ':' + match[2] : ''
}

function getRoomDetails(room: FreeRoomItem, capacityLabel: string, floorLabel: string): string {
  const parts: string[] = []
  if (room.capacity) {
    parts.push(capacityLabel + ' ' + room.capacity)
  }
  if (room.floor) {
    parts.push(floorLabel + ' ' + room.floor)
  }
  if (room.roomType) {
    parts.push(room.roomType)
  }
  return parts.join('  ·  ')
}

@Extend(Select)
function roomFilterStyle() {
  .font({ size: 15, weight: FontWeight.Medium })
  .borderRadius(20)
  .systemMaterial(controlMaterial())
  .optionWidth(OptionWidthMode.FIT_TRIGGER)
  .optionHeight(5 * 48 + 8) // 5 行系统菜单项，加上下内边距
  .showDefaultSelectedIcon(true)
  .selectedOptionFontColor($r('app.color.main_color'))
  .menuSystemMaterial(floatingMaterial())
}

@Builder
export function freeRoomPageBuilder() {
  FreeRoomPage()
}

@ComponentV2
struct FreeRoomPage {
  @Local private isLoading: boolean = true
  @Local private isSearching: boolean = false
  @Local private searchFailed: boolean = false
  @Local private days: RoomDay[] = []
  @Local private dateIndex: number = 0
  private roomScroller: Scroller = new Scroller()
  @Local private buildingIndex: number = 0
  @Local private startUnit: number = 1
  @Local private endUnit: number = 2
  @Local private roomName: string = ''
  @Local private buildingOptions: SelectOption[] = []
  @Local private startOptions: SelectOption[] = []
  @Local private endOptions: SelectOption[] = []
  @Local private occupancy: FreeRoomItem[] = []
  private endTimes: string[] = []
  private windows: Uint16Array = new Uint16Array(0)
  private buildings: FreeRoomBuilding[] = []
  private requestId: number = 0

  @Computed
  get rooms(): AvailableRoom[] {
    if (!this.occupancy.length) {
      return []
    }
    const capacityLabel = globalContext.resourceManager.getStringSync($r('app.string.room_capacity').id)
    const floorLabel = globalContext.resourceManager.getStringSync($r('app.string.room_floor').id)
    const keyword = this.roomName.trim().toLowerCase()
    const start = this.startUnit
    const end = this.endUnit
    const available: AvailableRoom[] = []
    for (let index = 0; index < this.occupancy.length; index++) {
      const room = this.occupancy[index]
      if (keyword && !room.name.toLowerCase().includes(keyword) && !room.roomCode.toLowerCase().includes(keyword)) {
        continue
      }
      const freeThrough = this.windows[index * this.endTimes.length + start - 1]
      if (freeThrough >= end) {
        available.push({
          id: room.id || room.roomCode,
          name: room.name,
          location: [room.buildingName, room.campusName].filter((part: string) => part.length > 0).join(' · '),
          details: getRoomDetails(room, capacityLabel, floorLabel),
          freeUntil: this.endTimes[freeThrough - 1]
        })
      }
    }
    return available
  }

  aboutToAppear(): void {
    this.loadFilters()
  }

  aboutToDisappear(): void {
    this.requestId++
  }

  private setPeriods(data: FreeRoomFilterData, now: Date): void {
    const maxUnit = data.maxUnit > 0 ? data.maxUnit : 12
    const starts: SelectOption[] = []
    const ends: SelectOption[] = []
    this.endTimes = []
    const currentTime = now.getHours().toString().padStart(2, '0') + ':' + now.getMinutes().toString().padStart(2, '0')
    let firstUnit = 1
    for (let unit = 1; unit <= maxUnit; unit++) {
      const item = data.timeTable.find((period: LessonTimeItem): boolean => period.index === unit.toString())
      const start = item ? getRoomTime(item.start) : ''
      const end = item ? getRoomTime(item.end) : ''
      this.endTimes.push(end)
      starts.push({ value: (unit.toString() + '   ' + start).trim() })
      ends.push({ value: (unit.toString() + '   ' + end).trim() })
      if (end && end <= currentTime) {
        firstUnit = unit + 1
      }
    }
    this.startOptions = starts
    this.endOptions = ends
    // 当天课程已结束时，优先展示明天的前两节。
    this.dateIndex = firstUnit > maxUnit ? 1 : 0
    this.startUnit = this.dateIndex === 1 ? 1 : firstUnit
    this.endUnit = Math.min(this.startUnit + 1, maxUnit)
  }

  private async loadFilters(): Promise<void> {
    const id = ++this.requestId
    this.isLoading = true
    this.buildingOptions = []
    let data: FreeRoomFilterData | undefined = undefined
    try {
      data = await network.getFreeRoomFilterData()
    } catch {
      data = undefined
    }
    if (id !== this.requestId) {
      return
    }
    this.isLoading = false
    if (!data || data.buildings.length === 0) {
      return
    }
    const now = new Date()
    this.days = createRoomDays(now)
    this.setPeriods(data, now)
    this.buildings = data.buildings
    this.buildingOptions = this.buildings.map((building: FreeRoomBuilding): SelectOption => {
      const campus = building.campusName ? ' · ' + building.campusName : ''
      return { value: building.name + campus }
    })
    this.buildingIndex = 0
    await this.searchRooms()
  }

  private async searchRooms(): Promise<void> {
    const id = ++this.requestId
    this.isSearching = true
    this.searchFailed = false
    this.occupancy = []
    const date = this.days[this.dateIndex].date
    const building = this.buildings[this.buildingIndex]
    let result: FreeRoomItem[] | undefined = undefined
    try {
      result = await network.getRoomOccupancy(date, building.id)
    } catch {
      result = undefined
    }
    // 切换日期或教学楼时，前一次查询可能更晚才返回。
    if (id !== this.requestId) {
      return
    }
    if (result) {
      try {
        this.windows = this.roomWindows(result)
        this.occupancy = result
      } catch {
        this.searchFailed = true
      }
    } else {
      this.searchFailed = true
    }
    this.isSearching = false
  }

  // 每批教室只计算一次，切换节次或输入房间号时直接查表。
  private roomWindows(rooms: FreeRoomItem[]): Uint16Array {
    const width = this.endTimes.length
    const cells = new Uint16Array(rooms.length * width)
    for (let row = 0; row < rooms.length; row++) {
      const units = rooms[row].occupyUnits
      for (let column = 0; column < Math.min(width, units.length); column++) {
        cells[row * width + column] = units.charCodeAt(column)
      }
    }
    computeRoomWindows(cells, width)
    return cells
  }

  @Builder
  dateSelector() {
    Scroll() {
      Row({ space: 3 }) {
        ForEach(this.days, (day: RoomDay, index: number) => {
          Button({ type: ButtonType.Capsule }) {
            Column({ space: 3 }) {
              Text(day.weekday)
                .fontSize(12)
                .fontColor(this.dateIndex === index ? $r('app.color.main_color') : $r('app.color.text_color'))
                .opacity(0.8)
              Text(day.date.slice(-2))
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.dateIndex === index ? $r('app.color.main_color') : $r('app.color.text_color'))
            }
          }
          .height(58)
          .accessibilityText(day.date + ' ' + day.weekday)
          .padding(0)
          .layoutWeight(1)
          .buttonStyle(ButtonStyleMode.NORMAL)
          .backgroundColor(this.dateIndex === index ? $r('app.color.glass_accent') : Color.Transparent)
          .onClick(() => {
            if (this.dateIndex !== index) {
              this.dateIndex = index
              this.searchRooms()
            }
          })
        }, (day: RoomDay, index: number) => index.toString() + day.date)
      }.width('100%').constraintSize({ minWidth: 326 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  periodSelector(isStart: boolean) {
    Column({ space: 6 }) {
      Text(isStart ? $r('app.string.room_start') : $r('app.string.room_end'))
        .fontSize(13)
        .opacity(0.72)
      Select(isStart ? this.startOptions : this.endOptions)
        .width('100%')
        .roomFilterStyle()
        .selected((isStart ? this.startUnit : this.endUnit) - 1)
        .value(isStart ? this.startOptions[this.startUnit - 1].value : this.endOptions[this.endUnit - 1].value)
        .onSelect((index: number) => {
          const unit = index + 1
          if (isStart) {
            this.startUnit = unit
            this.endUnit = Math.max(this.endUnit, unit)
          } else {
            this.endUnit = unit
            this.startUnit = Math.min(this.startUnit, unit)
          }
        })
    }.layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  filters() {
    Column({ space: 12 }) {
      this.dateSelector()
      Row({ space: 10 }) {
        Text($r('app.string.room_building'))
          .fontSize(14)
          .opacity(0.72)
        Select(this.buildingOptions)
          .layoutWeight(1)
          .roomFilterStyle()
          .selected(this.buildingIndex)
          .value(this.buildingOptions[this.buildingIndex].value)
          .onSelect((index: number) => {
            if (this.buildingIndex !== index) {
              this.buildingIndex = index
              this.searchRooms()
            }
          })
      }.width('100%')
      Row({ space: 10 }) {
        this.periodSelector(true)
        this.periodSelector(false)
      }.width('100%')
    }
    .padding(14)
    .width('100%')
    .attributeModifier(listCardMod)
  }

  @Builder
  private roomSearch() {
    Row() {
      Search({ value: this.roomName, placeholder: $r('app.string.room_search_hint') })
        .height(42)
        .textFont({ size: 15 })
        .borderRadius(21)
        .cancelButton({ style: CancelButtonStyle.INPUT })
        .systemMaterial(controlMaterial())
        .onChange((text: string) => {
          this.roomName = text
          if (!this.isLoading && this.buildingOptions.length > 0) {
            this.roomScroller.scrollToIndex(0)
          }
        })
    }
    .height(ROOM_SEARCH_HEIGHT)
    .width('100%')
    .padding({ left: 16, right: 16 })
  }

  @Builder
  roomCard(room: AvailableRoom) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text(room.name)
          .fontSize(19)
          .fontWeight(FontWeight.Medium)
          .layoutWeight(1)
        if (room.freeUntil) {
          Text() {
            Span($r('app.string.room_until'))
            Span(' ' + room.freeUntil)
          }
          .fontSize(14)
          .fontColor($r('app.color.main_color'))
        }
      }.width('100%')
      if (room.location) {
        Text(room.location)
          .fontSize(14)
          .opacity(0.72)
      }
      if (room.details) {
        Text(room.details)
          .fontSize(14)
          .opacity(0.72)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .attributeModifier(listCardMod)
  }

  build() {
    PageDestination({
      title: $r('app.string.free_room_query'),
      header: { builder: (): void => this.roomSearch(), height: ROOM_SEARCH_HEIGHT },
      onShown: () => {
        if (this.days.length > 0 && this.days[0].date !== formatRoomDate(new Date())) {
          this.loadFilters()
        }
      }
    }) {
      Stack() {
        if (this.isLoading) {
          LoadingProgress().size({ width: 56, height: 56 })
        } else if (this.buildingOptions.length === 0) {
          Column({ space: 12 }) {
            Text($r('app.string.acquisition_failed')).fontSize(18)
            Button($r('app.string.retry'))
              .attributeModifier(secondaryGlass)
              .onClick(() => {
                this.loadFilters()
              })
          }.transition(riseIn())
        } else {
          List({ space: 10, scroller: this.roomScroller }) {
            ListItem() {
              this.filters()
            }
            ListItem() {
              Row({ space: 10 }) {
                Column({ space: 4 }) {
                  Row({ space: 8 }) {
                    Text($r('app.string.room_available'))
                      .fontSize(18)
                      .fontWeight(FontWeight.Medium)
                    if (!this.isSearching && !this.searchFailed) {
                      Text(this.rooms.length.toString())
                        .fontSize(18)
                        .fontWeight(FontWeight.Medium)
                        .fontColor($r('app.color.main_color'))
                    }
                  }
                  Row({ space: 6 }) {
                    Text(this.days[this.dateIndex].date).fontSize(13)
                    if (this.dateIndex === 0) {
                      Text($r('app.string.room_today')).fontSize(13)
                    }
                  }.opacity(0.7)
                }.layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                if (this.isSearching) {
                  LoadingProgress().size({ width: 32, height: 32 })
                } else {
                  Button(this.searchFailed ? $r('app.string.retry') : $r('app.string.refresh'),
                    { type: ButtonType.Capsule })
                    .fontSize(15)
                    .attributeModifier(secondaryGlass)
                    .onClick(() => {
                      this.searchRooms()
                    })
                }
              }
              .width('100%')
              .padding({ left: 4, right: 4, top: 4 })
            }
            if (this.searchFailed) {
              ListItem() {
                Text($r('app.string.acquisition_failed'))
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .padding(24)
                  .fontColor($r('sys.color.warning'))
              }
            } else if (!this.isSearching && this.rooms.length === 0) {
              ListItem() {
                Column({ space: 8 }) {
                  Text($r('app.string.no_free_room'))
                    .fontSize(18)
                    .fontWeight(FontWeight.Medium)
                  Text($r('app.string.room_change_filters'))
                    .fontSize(14)
                    .opacity(0.7)
                }.width('100%')
                .padding({ top: 28, bottom: 28 })
              }
            } else {
              ForEach(this.rooms, (room: AvailableRoom) => {
                ListItem() {
                  this.roomCard(room)
                }
              }, (room: AvailableRoom): string =>
                [room.id, room.name, room.location, room.details, room.freeUntil].join('|'))
            }
          }
          .width('100%')
          .height('100%')
          .contentStartOffset(pageStartOffset() + ROOM_SEARCH_HEIGHT)
          .contentEndOffset(pageEndOffset())
          .scrollBar(BarState.Off)
        }
      }
      .padding({ left: 16, right: 16 })
      .attributeModifier(pageBodyMod)
      .width('100%')
    }
  }
}
