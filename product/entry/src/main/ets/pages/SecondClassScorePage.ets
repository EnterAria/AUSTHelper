import { PageDestination } from '../component/PageDestination'
import { pageBodyMod } from '../component/LightStyles'
import { ScRecord, ScReport } from '../component/SecondClassRecord'
import { indexPathStack } from '../util/ShareData'

@Builder
export function secondClassScorePageBuilder() {
  SecondClassScorePage()
}

@ComponentV2
struct SecondClassScorePage {
  @Local private report: ScReport | undefined = undefined

  build() {
    PageDestination({
      title: $r('app.string.second_class_score_report'),
      onReady: (context: NavDestinationContext) => {
        const data = context.pathInfo.param as ScReport | undefined
        this.report = data instanceof ScReport ? data : new ScReport()
      }
    }) {
      if (this.report) {
        ScRecord({
          report: this.report,
          detailed: true,
          onSessionChange: () => indexPathStack.pop()
        }).width('100%').attributeModifier(pageBodyMod)
      }
    }
  }
}
