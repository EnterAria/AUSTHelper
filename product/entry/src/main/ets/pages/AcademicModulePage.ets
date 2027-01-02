import { AcademicCourseDetail, AcademicModuleItem } from 'core'
import { academicProgressShareData } from '../util/ShareData'
import { PageDestination, pageStartOffset } from '../component/PageDestination'
import { listCardMod, pageBodyMod, pageEndOffset } from '../component/LightStyles'
import { indexPathStack } from '../util/ShareData'
import { globalContext } from '../entryability/EntryAbility'

function formatModuleMetric(value: number): string {
  if (!Number.isFinite(value) || value < 0) return '--'
  return value.toFixed(2)
    .replace(/\.00$/, '')
    .replace(/(\.\d)0$/, '$1')
}

function createEmptyAcademicModule(): AcademicModuleItem {
  return {
    title: '',
    parentTitle: '',
    totalCredit: 0,
    completedCredit: 0,
    remainingCredit: 0,
    remainingSubject: 0,
    isTopLevel: false,
    courses: []
  }
}

@Builder
export function academicModulePageBuilder() {
  AcademicModulePage()
}

@ComponentV2
struct AcademicModulePage {
  @Local module: AcademicModuleItem = createEmptyAcademicModule()

  private getProgressValue(current: number, total: number): number {
    if (!(total > 0) || !(current >= 0)) {
      return 0
    }
    return Math.min(current, total)
  }

  private getPageTitle(): string | Resource {
    return this.module.title.length > 0 ? this.module.title : $r('app.string.academic_progress')
  }

  private openCoursePage(course: AcademicCourseDetail): void {
    academicProgressShareData.selectedModule = this.module
    academicProgressShareData.selectedCourse = course
    indexPathStack.pushPathByName('academicCoursePage', undefined)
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
  private detailLine(label: ResourceStr, value: string) {
    Row() {
      Text(label).fontSize(15).opacity(0.7)
      Text(value)
        .fontSize(15)
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .opacity(0.9)
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceBetween)
  }

  @Builder
  private courseEntry(course: AcademicCourseDetail) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Flex({ justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Center }) {
        Column({ space: 8 }) {
          Text(course.subject)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Row({ space: 8 }) {
            this.capsule(
              `${globalContext.resourceManager.getStringSync($r('app.string.course_code').id)} ${course.courseCode}`,
              false
            )
          }.width('100%')

          Row({ space: 8 }) {
            this.capsule(
              `${globalContext.resourceManager.getStringSync($r('app.string.required_credit').id)} ${formatModuleMetric(course.requiredCredit)}`,
              false
            )
            this.capsule(
              `${globalContext.resourceManager.getStringSync($r('app.string.completed_credit').id)} ${formatModuleMetric(course.earnedCredit)}`,
              true
            )
          }.width('100%')

          if ((course.passText || '').trim().length > 0) {
            Row({ space: 8 }) {
              this.capsule(course.passText.trim(), course.passed)
            }.width('100%')
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Text((course.score || '--').trim() || '--')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .textAlign(TextAlign.End)
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(18)
            .fontColor([$r('sys.color.font')])
            .opacity(0.6)
        }.alignItems(HorizontalAlign.End)
      }
    }
    .attributeModifier(listCardMod)
    .padding(15)
    .onClick(() => {
      this.openCoursePage(course)
    })
  }

  aboutToAppear(): void {
    const selectedModule = academicProgressShareData.selectedModule
    if (selectedModule) {
      const courses: AcademicCourseDetail[] = []
      selectedModule.courses.forEach((course: AcademicCourseDetail) => {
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
      this.module = {
        title: selectedModule.title,
        parentTitle: selectedModule.parentTitle,
        totalCredit: selectedModule.totalCredit,
        completedCredit: selectedModule.completedCredit,
        remainingCredit: selectedModule.remainingCredit,
        remainingSubject: selectedModule.remainingSubject,
        isTopLevel: selectedModule.isTopLevel,
        courses: courses
      }
    }
  }

  build() {
    PageDestination({ title: this.getPageTitle() }) {
      Stack() {
        if (this.module.title.length == 0) {
          Column() {
            Text($r('app.string.no_module_detail'))
              .fontSize(20)
              .opacity(0.75)
          }
        } else {
          List({ space: 10 }) {
            ListItem() {
              Column({ space: 12 }) {
                if (this.module.parentTitle.trim().length > 0) {
                  Text(this.module.parentTitle)
                    .fontSize(14)
                    .opacity(0.65)
                }

                Row() {
                  Text(`${formatModuleMetric(this.module.completedCredit)}/${formatModuleMetric(this.module.totalCredit)}`)
                    .fontSize(28)
                    .fontWeight(FontWeight.Bold)
                  Text($r('app.string.module_progress'))
                    .fontSize(15)
                    .opacity(0.7)
                }.width('100%').justifyContent(FlexAlign.SpaceBetween)

                Progress({ value: this.getProgressValue(this.module.completedCredit, this.module.totalCredit), total: Math.max(this.module.totalCredit, 1) })
                  .style({ strokeWidth: 10, strokeRadius: 5 })
                  .color($r('app.color.main_color'))
                  .backgroundColor($r('app.color.start_window_background'))

                Row({ space: 8 }) {
                  this.capsule(
                    `${globalContext.resourceManager.getStringSync($r('app.string.required_credit').id)} ${formatModuleMetric(this.module.totalCredit)}`,
                    false
                  )
                  this.capsule(
                    `${globalContext.resourceManager.getStringSync($r('app.string.completed_credit').id)} ${formatModuleMetric(this.module.completedCredit)}`,
                    true
                  )
                }.width('100%')

                Column({ space: 8 }) {
                  this.detailLine($r('app.string.remaining_credit'), formatModuleMetric(this.module.remainingCredit))
                  this.detailLine($r('app.string.remaining_subject'), this.module.remainingSubject.toString())
                }.alignItems(HorizontalAlign.Start)
              }
              .width('100%')
              .attributeModifier(listCardMod)
              .padding(15)
              .alignItems(HorizontalAlign.Start)
            }

            if (this.module.courses.length > 0) {
              ForEach(this.module.courses, (course: AcademicCourseDetail) => {
                ListItem() {
                  this.courseEntry(course)
                }
              }, (course: AcademicCourseDetail) => course.id)
            } else {
              ListItem() {
                Column() {
                  Text($r('app.string.no_course_detail'))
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
        }
      }
      .width('100%')
      .attributeModifier(pageBodyMod)
    }
  }
}
