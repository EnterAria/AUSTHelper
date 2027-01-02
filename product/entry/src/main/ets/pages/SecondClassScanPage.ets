import { scanBarcode, scanCore } from '@kit.ScanKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { ScActionResult, ScScanInfo, parseScScanValue, scClient } from 'core';
import { globalContext } from '../entryability/EntryAbility';
import { showToast } from '../util/ToolsUtil';
import { pageBodyMod, pageEndOffset, primaryGlass, riseIn } from '../component/LightStyles'
import { PageDestination, pageStartOffset } from '../component/PageDestination'

const SCAN_CANCEL_ERROR: number = 1000500002

@Builder
export function secondClassScanBuilder() {
  SecondClassScanPage()
}

@ComponentV2
struct SecondClassScanPage {
  @Local private isScanning: boolean = false
  @Local private isSubmitting: boolean = false
  @Local private hasResult: boolean = false
  @Local private resultText: ResourceStr = ''
  @Local private lastSuccess: boolean = false

  private expectedId: string = ''

  private async startScan(): Promise<void> {
    if (this.isScanning || this.isSubmitting) {
      return
    }
    this.isScanning = true
    this.hasResult = false
    this.resultText = ''
    const options: scanBarcode.ScanOptions = {
      scanTypes: [scanCore.ScanType.QR_CODE]
    }
    try {
      const result = await scanBarcode.startScanForResult(globalContext, options)
      await this.handleSubmit(result.originalValue)
    } catch (e) {
      const error = e as BusinessError
      // 1000500002 为用户主动退出扫码页，静默返回
      if (error.code !== SCAN_CANCEL_ERROR) {
        this.hasResult = true
        this.lastSuccess = false
        this.resultText = $r('app.string.second_class_scan_fail')
      }
    }
    this.isScanning = false
  }

  private async handleSubmit(text: string): Promise<void> {
    const info: ScScanInfo | undefined = parseScScanValue(text)
    if (!info || !info.type || (this.expectedId && info.activityId !== this.expectedId)) {
      this.hasResult = true
      this.lastSuccess = false
      this.resultText = $r('app.string.second_class_scan_invalid')
      showToast($r('app.string.second_class_scan_invalid'))
      return
    }
    this.isSubmitting = true
    const result: ScActionResult = await scClient.signInOut(
      info.activityId, info.userId, info.type, info.sp)
    this.isSubmitting = false
    this.hasResult = true
    if (result.ok) {
      this.lastSuccess = true
      this.resultText = $r('app.string.second_class_sign_success')
      showToast($r('app.string.second_class_sign_success'))
    } else {
      this.lastSuccess = false
      this.resultText = result.msg.length > 0 ? result.msg : $r('app.string.second_class_operate_fail')
    }
  }

  build() {
    PageDestination({
      title: $r('app.string.second_class_scan'),
      onReady: (context: NavDestinationContext) => {
        const param = context.pathInfo.param as string | boolean | undefined
        this.expectedId = typeof param === 'string' ? param : ''
        this.startScan()
      }
    }) {
      Scroll() {
        Column({ space: 22 }) {
          Column({ space: 10 }) {
            Text($r('app.string.second_class_scan'))
              .fontSize(22)
              .fontWeight(FontWeight.Medium)
            Text($r('app.string.second_class_scan_tip'))
              .fontSize(14)
              .opacity(0.7)
              .textAlign(TextAlign.Center)
              .lineHeight(22)
          }.width('100%')
          .alignItems(HorizontalAlign.Center)

          if (this.hasResult) {
            Text(this.resultText)
              .fontSize(15)
              .fontColor(this.lastSuccess ? $r('app.color.main_color') : $r('sys.color.warning'))
              .textAlign(TextAlign.Center)
              .padding({ left: 20, right: 20 })
              .transition(riseIn())
          }

          Button({ type: ButtonType.Capsule }) {
            Row({ space: 8 }) {
              if (this.isScanning || this.isSubmitting) {
                LoadingProgress().size({ width: 20, height: 20 }).color($r('app.color.main_color'))
              }
              Text(this.hasResult ?
              $r('app.string.second_class_scan_again') : $r('app.string.second_class_scan_start'))
                .fontSize(17)
                .fontColor($r('app.color.main_color'))
            }.justifyContent(FlexAlign.Center)
          }
          .attributeModifier(primaryGlass)
          .width(220)
          .height(48)
          .enabled(!this.isScanning && !this.isSubmitting)
          .onClick(() => {
            this.startScan()
          })
        }
        .width('100%')
        .padding({ left: 24, right: 24, bottom: 16 })
        .justifyContent(FlexAlign.Center)
      }
      .width('100%')
      .attributeModifier(pageBodyMod)
      .contentStartOffset(pageStartOffset())
      .contentEndOffset(pageEndOffset())
      .scrollBar(BarState.Off)
    }
  }
}
