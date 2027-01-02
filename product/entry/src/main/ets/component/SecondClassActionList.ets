import { pageStartOffset } from './PageDestination'
import { controlMaterial, pageEndOffset } from './LightStyles'

const ACTION_HEIGHT = 48
const ACTION_GAP = 10
const CONTENT_GAP = 16

@ComponentV2
export struct ScActionButton {
  @Param @Require label: Resource
  @Param secondaryColor: Resource | undefined = undefined
  @Param canPress: boolean = true
  @Event action: () => void = () => {}

  build() {
    Button(this.label, { type: ButtonType.Capsule })
      .width('47%').height(ACTION_HEIGHT)
      .buttonStyle(ButtonStyleMode.NORMAL)
      .fontColor(this.secondaryColor ?? $r('app.color.main_color'))
      .backgroundColor(Color.Transparent)
      .backgroundEffect({
        radius: 18,
        saturation: 1.6,
        color: this.secondaryColor ? $r('app.color.sc_glass_surface') : $r('app.color.sc_glass_accent')
      })
      .border({ width: 0.85, color: $r('app.color.sc_glass_rim') })
      .shadow(ShadowStyle.OUTER_DEFAULT_MD)
      .systemMaterial(controlMaterial())
      .enabled(this.canPress)
      .onClick(() => this.action())
  }
}

@ComponentV2
export struct SecondClassActionList {
  @Param showActions: boolean = true
  @Param actionsEnabled: boolean = true
  @BuilderParam actions: () => void
  @BuilderParam items: () => void
  @Local private viewport: number = 0

  // 只模糊滑到按钮背后的正文，最后一项可以完整停在按钮上方。
  private edgeBlur(): LinearGradientBlurOptions {
    const height = Math.max(this.viewport, 1)
    const edge = Math.max(0.02, 1 - pageEndOffset(ACTION_HEIGHT + ACTION_GAP) / height)
    const start = Math.max(0.01, edge - CONTENT_GAP / height)
    return {
      direction: GradientDirection.Bottom,
      fractionStops: [[0, 0], [0, start], [1, edge], [1, 1]]
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      List({ space: 14 }) {
        this.items()
      }
      .width('100%').height('100%').clip(true)
      .padding({ left: 16, right: 16 })
      .contentStartOffset(pageStartOffset())
      .contentEndOffset(pageEndOffset(CONTENT_GAP + (this.showActions ? ACTION_HEIGHT + ACTION_GAP : 0)))
      .scrollBar(BarState.Off)
      .linearGradientBlur(this.showActions ? 20 : 0, this.edgeBlur())
      .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
        this.viewport = Number(size.height)
      })
      if (this.showActions) {
        Row({ space: 12 }) {
          this.actions()
        }
        .width('90%').constraintSize({ maxWidth: 420 }).height(ACTION_HEIGHT)
        .justifyContent(FlexAlign.Center)
        .margin({ bottom: pageEndOffset(ACTION_GAP) })
        .enabled(this.actionsEnabled)
      }
    }.width('100%').height('100%')
  }
}
