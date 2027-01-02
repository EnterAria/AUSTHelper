import {
  ChipGroupV2, ChipGroupV2Items, ChipGroupV2ItemConfig, ChipGroupV2ItemStyle, ChipGroupV2Padding,
  ChipGroupV2Space, ChipV2Size, ColorMetrics, LengthMetrics
} from '@kit.ArkUI'
import {
  SC_STATUS_CAN_ENROLL, SC_STATUS_FINISHED, SC_STATUS_MY_ALL, SC_STATUS_MY_ENROLLING,
  SC_STATUS_MY_RUNNING, SC_STATUS_MY_WAIT_ENROLL, SC_STATUS_MY_WAIT_START
} from 'core'
import { controlMaterial, floatingMaterial } from './LightStyles'

const STATUS_CODES = [SC_STATUS_MY_ENROLLING, SC_STATUS_MY_WAIT_ENROLL, SC_STATUS_MY_WAIT_START,
  SC_STATUS_MY_RUNNING, SC_STATUS_FINISHED]

@ObservedV2
export class ActivityFilters {
  readonly mine: boolean
  readonly homework: boolean
  readonly height: number
  @Trace sortIndex: number = 0
  @Trace statusIndex: number = 0
  @Trace searchKey: string = ''
  @Trace revision: number = 0
  @Trace keyword: string = ''

  constructor(mine: boolean, homework: boolean = false) {
    this.homework = homework
    this.mine = mine
    this.height = homework ? 0 : (mine ? 48 : 96)
  }

  status(): string {
    if (this.statusIndex === 0) {
      return this.mine ? SC_STATUS_MY_ALL : SC_STATUS_CAN_ENROLL
    }
    return STATUS_CODES[this.statusIndex - 1]
  }

  submit(): void {
    this.keyword = this.searchKey.trim()
    this.revision++
  }

  reset(): void {
    this.statusIndex = 0
    this.sortIndex = 0
    this.searchKey = ''
    this.submit()
  }
}

@ComponentV2
export struct ActivityFilterBar {
  @Param @Require filters: ActivityFilters
  private sortOptions: SelectOption[] = [
    { value: $r('app.string.second_class_sort_hot') },
    { value: $r('app.string.second_class_sort_new') },
    { value: $r('app.string.second_class_sort_start') },
    { value: $r('app.string.second_class_sort_hours') }
  ]
  private searchController: SearchController = new SearchController()

  @Computed
  get statusItems(): ChipGroupV2Items {
    const labels = [this.filters.mine ? $r('app.string.second_class_my_all') : $r('app.string.second_class_active'),
      $r('app.string.second_class_status_enrolling'), $r('app.string.second_class_status_wait_enroll'),
      $r('app.string.second_class_status_wait_start'), $r('app.string.second_class_status_running'),
      $r('app.string.second_class_status_finished')]
    const manager = this.getUIContext().getHostContext()?.resourceManager
    return new ChipGroupV2Items(labels.map((res: Resource): ChipGroupV2ItemConfig => {
      return { label: { text: manager?.getStringSync(res.id) ?? '', fontSize: LengthMetrics.fp(13) }, allowClose: false }
    }))
  }

  @Builder
  private searchRow() {
    Row({ space: 10 }) {
      Search({
        placeholder: $r('app.string.second_class_search_hint'),
        value: this.filters.searchKey,
        controller: this.searchController
      })
        .layoutWeight(1)
        .height(42)
        .borderRadius(21)
        .systemMaterial(controlMaterial())
        .searchButton($r('app.string.second_class_search'), {
          fontSize: 15, fontColor: $r('app.color.main_color')
        })
        .onChange((value: string) => {
          this.filters.searchKey = value
          if (!value && this.filters.keyword) {
            this.filters.submit()
          }
        })
        .onSubmit((value: string) => {
          this.filters.searchKey = value
          this.filters.submit()
          this.searchController.stopEditing()
        })

      Select(this.sortOptions)
        .selected(this.filters.sortIndex)
        .value(this.sortOptions[this.filters.sortIndex].value)
        .font({ size: 14, weight: FontWeight.Medium })
        .fontColor($r('app.color.text_color'))
        .height(42)
        .constraintSize({ maxWidth: '40%' })
        .borderRadius(21)
        .systemMaterial(controlMaterial())
        .menuSystemMaterial(floatingMaterial())
        .onSelect((index: number) => {
          if (index !== this.filters.sortIndex) {
            this.filters.sortIndex = index
            this.filters.submit()
          }
        })
    }
    .width('100%')
    .height(42)
    .padding({ left: 16, right: 16 })
  }

  build() {
    Column({ space: 4 }) {
      if (!this.filters.mine) {
        this.searchRow()
      }
      ChipGroupV2({
        items: this.statusItems,
        selectedIndexes: [this.filters.statusIndex],
        multiple: false,
        itemStyle: new ChipGroupV2ItemStyle({
          size: ChipV2Size.SMALL,
          fontColor: ColorMetrics.resourceColor($r('app.color.text_color')),
          selectedFontColor: ColorMetrics.resourceColor(Color.White),
          selectedBackgroundColor: ColorMetrics.resourceColor($r('app.color.agenda_surface')),
          backgroundSystemMaterial: controlMaterial(),
          selectedBackgroundSystemMaterial: controlMaterial($r('app.color.selected_material_tint'))
        }),
        chipGroupSpace: new ChipGroupV2Space({ startSpace: 16, itemSpace: 5, endSpace: 16 }),
        chipGroupPadding: new ChipGroupV2Padding({ top: 6, bottom: 6 }),
        onChange: (indexes: number[]) => {
          if (indexes.length === 1 && indexes[0] !== this.filters.statusIndex) {
            this.filters.statusIndex = indexes[0]
            this.filters.submit()
          }
        }
      })
    }
    .height(this.filters.height)
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }
}
