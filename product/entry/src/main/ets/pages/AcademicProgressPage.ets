import { AcademicCourseDetail, AcademicInfo, AcademicModuleItem, network, userData } from 'core'
import { indexPathStack, academicProgressShareData } from '../util/ShareData'
import { PageDestination, pageStartOffset } from '../component/PageDestination'
import { riseIn, listCardMod, pageBodyMod, pageEndOffset } from '../component/LightStyles'
import { globalContext } from '../entryability/EntryAbility'

function formatAcademicMetric(value: number): string {
  if (!Number.isFinite(value) || value < 0) return '--'
  return value.toFixed(2)
    .replace(/\.00$/, '')
    .replace(/(\.\d)0$/, '$1')
}

function formatAcademicText(value: string | undefined): string {
  const text = (value || '').trim()
  return text.length > 0 ? text : '--'
}

function createEmptyAcademicInfo(): AcademicInfo {
  return {
    totalCredit: 0,
    credit: 0,
    totalSubject: 0,
    subject: 0,
    remainingCredit: -1,
    remainingSubject: -1,
    completedModuleCount: 0,
    totalModuleCount: 0,
    progressPercent: -1,
    gpa: 0,
    gpaTotalRank: 0,
    gpaRank: 0,
    auditResult: '',
    auditTime: '',
    auditRemark: '',
    moduleItems: []
  }
}

@Builder
export function academicProgressPageBuilder() {
  AcademicProgressPage()
}

@ComponentV2
struct AcademicProgressPage {
  @Local detail: AcademicInfo = createEmptyAcademicInfo()
  @Local isLoading: boolean = true
  @Local private curriculumOnly: boolean = false
  @Local isFail: boolean = false

  private cloneAcademicInfo(source: AcademicInfo): AcademicInfo {
    const moduleItems: AcademicModuleItem[] = []
    source.moduleItems.forEach((module: AcademicModuleItem) => {
      const courses: AcademicCourseDetail[] = []
      module.courses.forEach((course: AcademicCourseDetail) => {
        const courseItem: AcademicCourseDetail = {
          id: course.id,
          courseCode: course.courseCode,
          subject: course.subject,
          requiredCredit: course.requiredCredit,
          earnedCredit: course.earnedCredit,
          score: course.score,
          passText: course.passText,
          passed: course.passed,
          notes: course.notes
        }
        courses.push(courseItem)
      })
      const moduleItem: AcademicModuleItem = {
        title: module.title,
        parentTitle: module.parentTitle,
        totalCredit: module.totalCredit,
        completedCredit: module.completedCredit,
        remainingCredit: module.remainingCredit,
        remainingSubject: module.remainingSubject,
        isTopLevel: module.isTopLevel,
        courses: courses
      }
      moduleItems.push(moduleItem)
    })

    return {
      totalCredit: source.totalCredit,
      credit: source.credit,
      totalSubject: source.totalSubject,
      subject: source.subject,
      remainingCredit: source.remainingCredit,
      remainingSubject: source.remainingSubject,
      completedModuleCount: source.completedModuleCount,
      totalModuleCount: source.totalModuleCount,
      progressPercent: source.progressPercent,
      gpa: source.gpa,
      gpaTotalRank: source.gpaTotalRank,
      gpaRank: source.gpaRank,
      auditResult: source.auditResult,
      auditTime: source.auditTime,
      auditRemark: source.auditRemark,
      moduleItems: moduleItems
    }
  }

  private getTopLevelModules(): AcademicModuleItem[] {
    const list: AcademicModuleItem[] = []
    this.detail.moduleItems.forEach((module: AcademicModuleItem) => {
      if (module.isTopLevel) {
        list.push(module)
      }
    })
    return list
  }

  private getChildModules(parentTitle: string): AcademicModuleItem[] {
    const list: AcademicModuleItem[] = []
    this.detail.moduleItems.forEach((module: AcademicModuleItem) => {
      if (!module.isTopLevel && module.parentTitle === parentTitle) {
        list.push(module)
      }
    })
    return list
  }

  private getProgressValue(current: number, total: number): number {
    if (!(total > 0) || !(current >= 0)) {
      return 0
    }
    return Math.min(current, total)
  }

  private hasAuditInfo(): boolean {
    return this.detail.auditResult.trim().length > 0 ||
      this.detail.auditTime.trim().length > 0 ||
      this.detail.auditRemark.trim().length > 0
  }

  private hasRemainingInfo(): boolean {
    return this.detail.remainingCredit >= 0 || this.detail.remainingSubject >= 0
  }

  private hasModuleProgress(): boolean {
    return this.detail.totalModuleCount > 0
  }

  private getRemainingSummary(): string {
    const parts: string[] = []
    if (this.detail.remainingCredit >= 0) {
      parts.push(`${globalContext.resourceManager.getStringSync($r('app.string.remaining_credit').id)} ${formatAcademicMetric(this.detail.remainingCredit)}`)
    }
    if (this.detail.remainingSubject >= 0) {
      parts.push(`${globalContext.resourceManager.getStringSync($r('app.string.remaining_subject').id)} ${this.detail.remainingSubject}`)
    }
    return parts.join(' / ')
  }

  private getModuleSummary(): string {
    return `${globalContext.resourceManager.getStringSync($r('app.string.module_progress').id)} ` +
      `${this.detail.completedModuleCount}/${this.detail.totalModuleCount}`
  }

  private openModulePage(module: AcademicModuleItem): void {
    academicProgressShareData.selectedModule = module
    academicProgressShareData.selectedCourse = undefined
    indexPathStack.pushPathByName('academicModulePage', undefined)
  }

  @Builder
  private capsule(text: string, highlight: boolean) {
    Text(text)
      .fontSize(13)
      .fontColor(highlight ? $r('app.color.main_color') : $r('app.color.text_color'))
      .opacity(highlight ? 1 : 0.75)
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .backgroundColor($r('app.color.start_window_background'))
      .borderRadius(12)
  }

  @Builder
  private metricProgress(label: ResourceStr, current: number, total: number) {
    Column({ space: 6 }) {
      Flex({ justifyContent: FlexAlign.SpaceBetween }) {
        Text(label).fontSize(17).fontWeight(FontWeight.Medium)
        Text(`${formatAcademicMetric(current)}/${formatAcademicMetric(total)}`).fontSize(17).opacity(0.75)
      }

      Progress({ value: this.getProgressValue(current, total), total: Math.max(total, 1) })
        .style({ strokeWidth: 10, strokeRadius: 5 })
        .color($r('app.color.main_color'))
        .backgroundColor($r('app.color.start_window_background'))
    }.alignItems(HorizontalAlign.Start)
  }

  @Builder
  private infoLine(label: ResourceStr, value: string) {
    Row() {
      Text(label).fontSize(15).opacity(0.7)
      Text(formatAcademicText(value))
        .fontSize(15)
        .opacity(0.9)
        .layoutWeight(1)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceBetween)
  }

  @Builder
  private moduleEntry(module: AcademicModuleItem) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Flex({ justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
        Column({ space: 8 }) {
          Text(module.title)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row({ space: 8 }) {
            this.capsule(
              `${globalContext.resourceManager.getStringSync($r('app.string.completed_credit').id)} ${formatAcademicMetric(module.completedCredit)}`,
              true
            )
            this.capsule(
              `${globalContext.resourceManager.getStringSync($r('app.string.remaining_credit').id)} ${formatAcademicMetric(module.remainingCredit)}`,
              false
            )
          }.width('100%')
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)

        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(20)
          .fontColor([$r('sys.color.font')])
          .opacity(0.65)
      }
    }
    .backgroundColor($r('app.color.start_window_background'))
    .borderRadius(16)
    .padding(12)
    .onClick(() => {
      this.openModulePage(module)
    })
  }

  aboutToAppear(): void {
    const saved = academicProgressShareData.academicInfo
    if (saved) {
      this.detail = this.cloneAcademicInfo(saved)
      this.isLoading = false
    } else {
      this.loadDetail()
    }
  }

  private async loadDetail(): Promise<void> {
    const owner = userData.mobileSession.userCode
    this.isLoading = true
    this.isFail = false
    try {
      const detail = await network.getAcademicInfo()
      if (detail && owner === userData.mobileSession.userCode) {
        this.detail = this.cloneAcademicInfo(detail)
        academicProgressShareData.academicInfo = detail
      } else {
        this.isFail = true
      }
    } catch {
      this.isFail = true
    } finally {
      this.isLoading = false
    }
  }

  build() {
    PageDestination({
      title: this.curriculumOnly ? $r('app.string.campus_plan') : $r('app.string.academic_progress'),
      onReady: (context: NavDestinationContext) => {
        this.curriculumOnly = context.pathInfo.param === 'curriculum'
      }
    }) {
      Stack() {
        if (this.isLoading) {
          LoadingProgress().size({ width: 100, height: 100 })
        } else if (this.isFail) {
          Column({ space: 6 }) {
            Text($r('app.string.acquisition_failed'))
              .fontSize(30)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('sys.color.warning'))
            Text($r('app.string.retry'))
              .fontSize(18)
              .fontColor($r('app.color.main_color'))
              .clickEffect({ level: ClickEffectLevel.LIGHT, scale: 0.9 })
              .onClick(() => {
                this.loadDetail()
              })
          }.transition(riseIn())
        } else {
          List({ space: 10 }) {
            if (!this.curriculumOnly) {
              ListItem() {
                Column({ space: 14 }) {
                  Row() {
                    Column({ space: 4 }) {
                      Text($r('app.string.gpa')).fontSize(14).opacity(0.7)
                      Text(formatAcademicMetric(this.detail.gpa))
                        .fontSize(32)
                        .fontWeight(FontWeight.Bold)
                    }.alignItems(HorizontalAlign.Start)

                    if (this.detail.gpaRank > 0 && this.detail.gpaTotalRank > 0) {
                      Column({ space: 4 }) {
                        Text($r('app.string.ranking')).fontSize(14).opacity(0.7)
                        Text(`${this.detail.gpaRank}/${this.detail.gpaTotalRank}`)
                          .fontSize(22)
                          .fontWeight(FontWeight.Medium)
                      }.alignItems(HorizontalAlign.End)
                    }
                  }.width('100%').justifyContent(FlexAlign.SpaceBetween)

                  Row({ space: 8 }) {
                    this.capsule(
                      `${globalContext.resourceManager.getStringSync($r('app.string.credit').id)} ${formatAcademicMetric(this.detail.credit)}/${formatAcademicMetric(this.detail.totalCredit)}`,
                      true
                    )
                    this.capsule(
                      `${globalContext.resourceManager.getStringSync($r('app.string.subject').id)} ${formatAcademicMetric(this.detail.subject)}/${formatAcademicMetric(this.detail.totalSubject)}`,
                      false
                    )
                  }.width('100%')

                  if (this.hasRemainingInfo() || this.hasModuleProgress()) {
                    Column({ space: 8 }) {
                      if (this.hasRemainingInfo()) {
                        Text(this.getRemainingSummary())
                          .fontSize(14)
                          .opacity(0.75)
                      }
                      if (this.hasModuleProgress()) {
                        Text(this.getModuleSummary())
                          .fontSize(14)
                          .opacity(0.75)
                      }
                    }.alignItems(HorizontalAlign.Start)
                  }

                  if (this.hasAuditInfo()) {
                    Column({ space: 8 }) {
                      if (this.detail.auditResult.trim().length > 0) {
                        this.infoLine($r('app.string.audit_result'), this.detail.auditResult)
                      }
                      if (this.detail.auditTime.trim().length > 0) {
                        this.infoLine($r('app.string.audit_time'), this.detail.auditTime)
                      }
                      if (this.detail.auditRemark.trim().length > 0) {
                        this.infoLine($r('app.string.audit_remark'), this.detail.auditRemark)
                      }
                    }.alignItems(HorizontalAlign.Start)
                  }
                }
                .width('100%')
                .attributeModifier(listCardMod)
                .padding(15)
                .alignItems(HorizontalAlign.Start)
              }
            }

            if (this.detail.moduleItems.length > 0) {
              ForEach(this.getTopLevelModules(), (topModule: AcademicModuleItem) => {
                ListItem() {
                  Column({ space: 12 }) {
                    Row() {
                      Text(topModule.title)
                        .fontSize(20)
                        .fontWeight(FontWeight.Medium)
                        .layoutWeight(1)
                      Text(`${formatAcademicMetric(topModule.completedCredit)}/${formatAcademicMetric(topModule.totalCredit)}`)
                        .fontSize(15)
                        .opacity(0.75)
                    }.width('100%').justifyContent(FlexAlign.SpaceBetween)

                    Progress({ value: this.getProgressValue(topModule.completedCredit, topModule.totalCredit), total: Math.max(topModule.totalCredit, 1) })
                      .style({ strokeWidth: 10, strokeRadius: 5 })
                      .color($r('app.color.main_color'))
                      .backgroundColor($r('app.color.start_window_background'))

                    Row({ space: 8 }) {
                      this.capsule(
                        `${globalContext.resourceManager.getStringSync($r('app.string.completed_credit').id)} ${formatAcademicMetric(topModule.completedCredit)}`,
                        true
                      )
                      this.capsule(
                        `${globalContext.resourceManager.getStringSync($r('app.string.remaining_credit').id)} ${formatAcademicMetric(topModule.remainingCredit)}`,
                        false
                      )
                    }.width('100%')

                    Row({ space: 8 }) {
                      this.capsule(
                        `${globalContext.resourceManager.getStringSync($r('app.string.remaining_subject').id)} ${topModule.remainingSubject}`,
                        false
                      )
                    }.width('100%')

                    if (this.getChildModules(topModule.title).length > 0) {
                      Column({ space: 8 }) {
                        ForEach(this.getChildModules(topModule.title), (module: AcademicModuleItem) => {
                          this.moduleEntry(module)
                        }, (module: AcademicModuleItem) => `${module.parentTitle}|${module.title}`)
                      }.alignItems(HorizontalAlign.Start)
                    } else if (topModule.courses.length > 0) {
                      this.moduleEntry(topModule)
                    }
                  }
                  .width('100%')
                  .attributeModifier(listCardMod)
                  .padding(15)
                  .alignItems(HorizontalAlign.Start)
                }
              }, (topModule: AcademicModuleItem) => topModule.title)
            } else {
              ListItem() {
                Column() {
                  Text(this.curriculumOnly ? $r('app.string.campus_empty_plan') : $r('app.string.no_module_detail'))
                    .fontSize(18)
                    .opacity(0.75)
                }
                .width('100%')
                .padding({ top: 40, bottom: 40 })
                .alignItems(HorizontalAlign.Center)
                .attributeModifier(listCardMod)
              }
            }
          }
          .height('100%')
          .margin({ left: 16, right: 16 })
          .contentStartOffset(pageStartOffset())
          .contentEndOffset(pageEndOffset())
          .scrollBar(BarState.Off)
          .chainAnimation(true)
          .transition(riseIn())
        }
      }
      .width('100%')
      .attributeModifier(pageBodyMod)
    }
  }
}
