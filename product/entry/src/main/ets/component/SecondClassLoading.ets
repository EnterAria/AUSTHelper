import { pageEndOffset } from './LightStyles'
import { PAGE_START } from './PageDestination'

@ComponentV2
export struct ScLoading {
  @Param filterHeight: number = 0
  @Param bottomSpacing: number = 16

  build() {
    Stack({ alignContent: Alignment.Center }) {
      LoadingProgress().size({ width: 42, height: 42 })
    }
    .width('100%')
    .height('100%')
    .padding({ top: PAGE_START + this.filterHeight, bottom: pageEndOffset(this.bottomSpacing) })
  }
}
