import { AustLoggerComponent, austLogger } from 'austlogger'
import { globalContext } from '../entryability/EntryAbility'
import { SymbolGlyphModifier } from '@kit.ArkUI'
import { PAGE_START, PageDestination } from '../component/PageDestination'
import { pageBodyMod, pageEndOffset } from '../component/LightStyles'

@Builder
export function logPageBuilder() {
  PageDestination({
    title: $r('app.string.diagnostic_logs'),
    menus: [
      {
        value: $r('app.string.logs_clear'),
        symbolIcon: new SymbolGlyphModifier($r('sys.symbol.trash')),
        action: () => austLogger.clearLog()
      },
      {
        value: $r('app.string.logs_export'),
        symbolIcon: new SymbolGlyphModifier($r('sys.symbol.share')),
        action: () => austLogger.exportLog('AUSTHelper', globalContext)
      }
    ]
  }) {
    AustLoggerComponent({ topInset: PAGE_START, bottomInset: pageEndOffset() })
      .width('100%')
      .attributeModifier(pageBodyMod)
      .padding({ left: 16, right: 16 })
  }
}
