import {
  AbilityConstant, common, Configuration, UIAbility,
  Want
} from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import {
  setLanguage
} from '../util/ToolsUtil';
import { settingsData } from '../util/ShareData';
import { preferencesUtil } from 'preference';
import { userData } from 'core';
import { windowsUtil } from '../util/WindowsUtil';

export let globalContext: common.UIAbilityContext

export default class EntryAbility extends UIAbility {

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    globalContext = this.context
    preferencesUtil.init(this.context)
    userData.init()
    settingsData.init()
    setLanguage(preferencesUtil.getPreferencesValue('aust', 'language', 0) as number)
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowsUtil.prepareWindow(windowStage, this.context.config.colorMode).then(() => {
      windowStage.loadContent('pages/Index', (err) => {
        if (!err?.code) {
          windowsUtil.initWindow(windowStage)
        }
      })
    })
  }

  onConfigurationUpdate(config: Configuration): void {
    if (config.colorMode !== undefined) {
      windowsUtil.updateStatusBar(config.colorMode)
    }
  }
}
