import { KeyboardAvoidMode } from '@kit.ArkUI'
import { picker } from '@kit.CoreFileKit'
import { ScActivityDetail, ScAttachment, ScUpload, scClient } from 'core'
import { globalContext } from '../entryability/EntryAbility'
import { indexPathStack } from '../util/ShareData'
import { openScFile, ScWorkRoute } from '../util/SecondClassShare'
import { showToast } from '../util/ToolsUtil'
import { PageDestination } from '../component/PageDestination'
import { ScActionButton, SecondClassActionList } from '../component/SecondClassActionList'
import { destructiveGlass, listCardMod, pageBodyMod, secondaryGlass } from '../component/LightStyles'
import { ScLoading } from '../component/SecondClassLoading'

@Builder
export function secondClassWorkBuilder() {
  SecondClassWorkPage()
}

@ComponentV2
struct SecondClassWorkPage {
  private route: ScWorkRoute | undefined = undefined
  private session = scClient.session
  private active: boolean = true
  private visible: boolean = false
  private keyboardMode: KeyboardAvoidMode | undefined = undefined
  @Local private detail: ScActivityDetail = new ScActivityDetail()
  @Local private text: string = ''
  @Local private files: ScAttachment[] = []
  @Local private uploads: ScUpload[] = []
  @Local private loading: boolean = true
  @Local private failed: boolean = false
  @Local private editing: boolean = false
  @Local private busy: boolean = false

  aboutToDisappear(): void {
    this.active = false
    this.restoreKeyboardMode()
  }

  private restoreKeyboardMode(): void {
    if (this.keyboardMode !== undefined) {
      this.getUIContext().setKeyboardAvoidMode(this.keyboardMode)
      this.keyboardMode = undefined
    }
  }

  private async load(): Promise<void> {
    this.loading = true
    this.failed = false
    try {
      if (!this.detail.id || !scClient.hasSession() || this.session !== scClient.session) {
        this.failed = true
        return
      }
      if (this.detail.isPostHomework) {
        const work = await scClient.getWork(this.detail.id)
        this.text = work.introduce
        this.files = work.attachment
      } else {
        this.editing = true
      }
    } catch {
      this.failed = true
    } finally {
      this.loading = false
    }
  }

  private async pick(): Promise<void> {
    const remaining = 9 - this.files.length - this.uploads.length
    if (this.busy || remaining <= 0) {
      return
    }
    this.busy = true
    try {
      const options = new picker.DocumentSelectOptions()
      options.maxSelectNumber = remaining
      const paths = await new picker.DocumentViewPicker(globalContext).select(options)
      if (paths.length > remaining) {
        throw new Error('Too many files')
      }
      const added: ScUpload[] = []
      for (const path of paths) {
        added.push(await ScUpload.read(path))
      }
      this.uploads = this.uploads.concat(added)
    } catch {
      showToast($r('app.string.sc_work_file_error'))
    } finally {
      this.busy = false
    }
  }

  private confirm(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.sc_work_submit'),
      message: this.detail.isPostHomework ? $r('app.string.sc_work_update') : $r('app.string.sc_work_confirm'),
      primaryButton: { value: $r('app.string.cancel'), action: () => {} },
      secondaryButton: { value: $r('app.string.sc_work_submit'), action: () => this.submit() }
    })
  }

  private async submit(): Promise<void> {
    if (this.busy || !this.active || !this.editing || !this.text.trim() || this.text.length > 300) {
      return
    }
    if (this.session !== scClient.session || !scClient.hasSession()) {
      showToast($r('app.string.second_class_login_title'))
      return
    }
    this.busy = true
    try {
      const result = await scClient.submitWork(this.detail.id, this.text, this.files, this.uploads)
      if (result.ok) {
        this.route?.onSubmitted()
        if (this.active && this.visible) {
          showToast($r('app.string.sc_work_done'))
          indexPathStack.pop()
        }
      } else if (this.active) {
        showToast(result.msg || $r('app.string.second_class_operate_fail'))
      }
    } catch {
      if (this.active) {
        showToast($r('app.string.sc_work_upload_error'))
      }
    } finally {
      this.busy = false
    }
  }

  @Builder
  private fileRow(name: string, url: string, index: number) {
    Row({ space: 12 }) {
      Text(name || $r('app.string.sc_work_attachment'))
        .fontSize(15).fontColor(url ? $r('app.color.main_color') : $r('app.color.text_color'))
        .layoutWeight(1)
        .onClick(() => {
          if (url) {
            openScFile(url)
          }
        })
      if (this.editing) {
        Button($r('app.string.sc_work_remove'))
          .attributeModifier(destructiveGlass).fontSize(14)
          .constraintSize({ maxWidth: '48%', minHeight: 36 })
          .enabled(!this.busy)
          .onClick(() => {
            if (url) {
              this.files = this.files.filter((entry: ScAttachment, i: number) => i !== index)
            } else {
              this.uploads = this.uploads.filter((entry: ScUpload, i: number) => i !== index)
            }
          })
      }
    }.width('100%').constraintSize({ minHeight: 44 })
  }

  @Builder
  private workActions() {
    if (this.busy) {
      LoadingProgress().size({ width: 40, height: 40 })
    } else {
      if (this.editing) {
        ScActionButton({
          label: $r('app.string.sc_work_add'),
          appearance: secondaryGlass,
          canPress: this.files.length + this.uploads.length < 9,
          action: () => this.pick()
        })
      }
      ScActionButton({
        label: this.editing ? $r('app.string.sc_work_submit') : $r('app.string.sc_work_edit'),
        canPress: !this.editing || (this.text.trim().length > 0 && this.text.length <= 300),
        action: () => {
          if (this.editing) {
            this.confirm()
          } else {
            this.editing = true
          }
        }
      })
    }
  }

  @Builder
  private form() {
    ListItem() {
      Column({ space: 14 }) {
        Text(this.detail.name).fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_color'))
        if (this.editing) {
          TextArea({ text: this.text, placeholder: $r('app.string.sc_work_body') })
            .constraintSize({ minHeight: 148, maxHeight: 300 })
            .fontSize(16).enabled(!this.busy)
            .onChange((text: string) => {
              this.text = text
            })
          Text(this.text.length + ' / 300').fontSize(13).width('100%').textAlign(TextAlign.End)
            .fontColor(this.text.length > 300 ? $r('app.color.activity_destructive') : $r('sys.color.font_secondary'))
          Text($r('app.string.sc_work_limit')).fontSize(13).fontColor($r('sys.color.font_secondary'))
        } else {
          Text(this.text).fontSize(16).fontColor($r('app.color.text_color')).copyOption(CopyOptions.LocalDevice)
        }
      }.alignItems(HorizontalAlign.Start).padding(18).width('100%').attributeModifier(listCardMod)
    }
    if (this.files.length || this.uploads.length) {
      ListItem() {
        Column({ space: 8 }) {
          Text($r('app.string.sc_work_attachment')).fontSize(17).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_color'))
          ForEach(this.files, (item: ScAttachment, index: number) => {
            this.fileRow(item.name, item.url, index)
          }, (item: ScAttachment, index: number) => index + ':' + item.url)
          ForEach(this.uploads, (item: ScUpload, index: number) => {
            this.fileRow(item.name, '', index)
          }, (item: ScUpload, index: number) => index + ':' + item.path)
        }.alignItems(HorizontalAlign.Start).padding(18).width('100%').attributeModifier(listCardMod)
      }
    }
  }

  build() {
    PageDestination({
      title: $r('app.string.sc_work'),
      onShown: () => {
        this.visible = true
        const ui = this.getUIContext()
        this.keyboardMode = this.keyboardMode ?? ui.getKeyboardAvoidMode()
        ui.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)
      },
      onHidden: () => {
        this.visible = false
        this.restoreKeyboardMode()
      },
      onReady: (context: NavDestinationContext) => {
        const route = context.pathInfo.param as ScWorkRoute | undefined
        if (route instanceof ScWorkRoute) {
          this.route = route
          this.detail = route.detail
        }
        this.load()
      }
    }) {
      Column() {
        if (this.loading) {
          ScLoading()
        } else if (this.failed) {
          Text($r('app.string.acquisition_failed')).margin(12)
          Button($r('app.string.retry'))
            .attributeModifier(secondaryGlass)
            .onClick(() => this.load())
        } else {
          SecondClassActionList({
            actions: (): void => this.workActions(),
            items: (): void => this.form()
          })
        }
      }.width('100%').justifyContent(FlexAlign.Center).attributeModifier(pageBodyMod)
    }
  }
}
