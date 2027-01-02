import lazy { display, window } from '@kit.ArkUI'
import lazy { ConfigurationConstant, Context } from '@kit.AbilityKit'
import lazy { deviceInfo, settings } from '@kit.BasicServicesKit'
import lazy { austLogger } from 'austlogger'

@ObservedV2
export class WindowsUtil {
  windowClass ?: window.Window
  @Trace windowWidth: number = 0
  @Trace windowHeight: number = 0
  // PC 使用自绘标题栏，移动端仅为前景内容预留状态栏与挖孔区域。
  @Trace windowTopRect: number = 0
  @Trace topInset: number = 0
  @Trace bottomInset: number = 0
  @Trace isHicar: boolean = false
  @Trace isPC: boolean = false
  @Trace windowState: window.WindowStatusType = window.WindowStatusType.UNDEFINED
  @Trace windowHighlight: boolean = true
  @Trace windowDragging: boolean = false
  @Trace keyboardHeight: number = 0
  @Trace windowForeground: boolean = true
  private uiContext: UIContext | undefined

  async prepareWindow(windowStage: window.WindowStage, mode?: ConfigurationConstant.ColorMode): Promise<void> {
    try {
      this.windowClass = windowStage.getMainWindowSync()
      await this.windowClass.setWindowLayoutFullScreen(true)
    } catch {
      austLogger.addLog('WindowsUtil', 'Full-screen layout unavailable')
    }
    await this.updateStatusBar(mode)
  }

  async updateStatusBar(mode?: ConfigurationConstant.ColorMode): Promise<void> {
    try {
      await this.windowClass?.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        statusBarContentColor: mode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? '#FFFFFFFF' : '#FF000000'
      })
    } catch {
      austLogger.addLog('WindowsUtil', 'Status bar style unavailable')
    }
  }

  initWindow(windowStage: window.WindowStage) {
    try {
      this.windowClass = windowStage.getMainWindowSync()
      this.uiContext = this.windowClass.getUIContext()
      const uiContext = this.uiContext
      const mainWindow = this.windowClass
      const system = window.AvoidAreaType.TYPE_SYSTEM
      const cutout = window.AvoidAreaType.TYPE_CUTOUT
      const updateTopInset = (): void => {
        const statusHeight = mainWindow.getWindowAvoidArea(system).topRect.height
        const cutoutHeight = mainWindow.getWindowAvoidArea(cutout).topRect.height
        this.topInset = uiContext.px2vp(Math.max(statusHeight, cutoutHeight))
      }
      updateTopInset()
      const indicator = window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR
      this.bottomInset = uiContext.px2vp(this.windowClass.getWindowAvoidArea(indicator).bottomRect.height)
      this.windowClass.on('avoidAreaChange', (change) => {
        if (change.type === system || change.type === cutout) {
          updateTopInset()
        } else if (change.type === indicator) {
          this.bottomInset = uiContext.px2vp(change.area.bottomRect.height)
        }
      })
      try {
        this.windowClass.setWindowDecorVisible(false)
        this.windowClass.setWindowTitleButtonVisible(false, false, false)
        this.windowClass.setWindowDecorHeight(50)
      } catch {
      }
      this.windowTopRect = this.windowClass.getWindowDecorHeight()
      windowsUtil.pcMode(this.uiContext.getHostContext()!)
      this.windowState = this.windowClass.getWindowStatus()
      this.windowClass.on('windowRectChange', (event) => {
        if (event.reason == window.RectChangeReason.DRAG_START) {
          this.windowDragging = true
        } else if (event.reason == window.RectChangeReason.DRAG_END) {
          this.windowDragging = false
        }

      })
      this.windowClass.on('windowStatusChange', (state) => {
        this.windowState = state
      })
      this.windowClass.on('windowSizeChange', (size) => {
        this.updateScreenSize(size.width, size.height)
      })
      this.windowClass.on('windowHighlightChange', (state) => {
        animateToImmediately({ duration: 150, curve: Curve.Ease }, () => this.windowHighlight = state)
      })
      this.windowClass.on('keyboardHeightChange', (height) => {
        this.keyboardHeight = this.uiContext!.px2vp(height)
      })
    } catch {
    }
  }

  setBarState(status: boolean, navigationIndicator: boolean) {
    try {
      if (this.windowClass) {
        this.windowClass.setSpecificSystemBarEnabled('status', status)
        this.windowClass.setSpecificSystemBarEnabled('navigationIndicator', navigationIndicator)
      }
    } catch {
    }
  }

  setKeepScreenOn(isOn: boolean) {
    try {
      if (this.windowClass) {
        this.windowClass.setWindowKeepScreenOn(isOn)
      }
    } catch {
    }
  }

  setOrientation(orientation: window.Orientation) {
    try {
      if (this.windowClass) {
        this.windowClass.setPreferredOrientation(orientation)
      }
    } catch {
    }
  }

  private hiCarMode() {
    const displayName = display.getDisplayByIdSync(this.windowClass?.getWindowProperties().displayId).name.toUpperCase()
    this.isHicar = (displayName == 'HICAR' || displayName == 'SUPERLAUNCHER')
  }

  private pcMode(context: Context) {
    if (deviceInfo.deviceType == '2in1') {
      AppStorage.setOrCreate('pcMode', true)
      this.isPC = true
      austLogger.addLog('ScreenUtil', `pcMode: true`)
    } else {
      const pcMode =
        settings.getValueSync(context, 'window_pcmode_switch_status', 'false', settings.domainName.USER_PROPERTY) ===
          'true'
      austLogger.addLog('ScreenUtil', `pcMode: ${pcMode}`)
      this.isPC = pcMode
      settings.registerKeyObserver(context, 'window_pcmode_switch_status', settings.domainName.USER_PROPERTY, () => {
        const pcMode =
          settings.getValueSync(context, 'window_pcmode_switch_status', 'false', settings.domainName.USER_PROPERTY) ===
            'true'
        this.isPC = pcMode
        if (pcMode) {
          try {
            this.windowClass?.setWindowTitleButtonVisible(false, false, false)
            this.windowClass?.setWindowDecorHeight(50)
          } catch {
          }
        }
        austLogger.addLog('ScreenUtil', `pcMode change: ${pcMode}`)
        setTimeout(() => {
          this.updateScreenSize()
        }, 1000)
      });
    }
  }

  private async updateScreenSize(width ?: number, height ?: number) {
    try {
      let windowWidth = this.uiContext!.px2vp(width ?? this.windowClass?.getWindowProperties().windowRect.width)
      let windowHeight = this.uiContext!.px2vp(height ?? this.windowClass?.getWindowProperties().windowRect.height)
      this.windowWidth = windowWidth
      this.windowHeight = windowHeight
      windowsUtil.hiCarMode()
    } catch {
    }
  }
}

export const windowsUtil = new WindowsUtil()
