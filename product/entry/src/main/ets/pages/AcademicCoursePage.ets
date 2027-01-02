import { AcademicCourseDetail, AcademicModuleItem } from 'core'
import { academicProgressShareData } from '../util/ShareData'
import { PageDestination, pageStartOffset } from '../component/PageDestination'
import { listCardMod, pageBodyMod, pageEndOffset } from '../component/LightStyles'

function formatCourseMetric(value: number): string {
  if (!Number.isFinite(value) || value < 0) return '--'
  return value.toFixed(2)
    .replace(/\.00$/, '')
    .replace(/(\.\d)0$/, '$1')
}

function formatCourseText(value: string | undefined): string {
  const text = (value || '').trim()
  return text.length > 0 ? text : '--'
}

function createEmptyAcademicCourse(): AcademicCourseDetail {
  return {
    id: '',
    courseCode: '',
    subject: '',
    requiredCredit: 0,
    earnedCredit: 0,
    score: '',
    passText: '',
    passed: false,
    notes: ''
  }
}

function createEmptyAcademicModuleContext(): AcademicModuleItem {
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
export function academicCoursePageBuilder() {
  AcademicCoursePage()
}

@ComponentV2
struct AcademicCoursePage {
  @Local course: AcademicCourseDetail = createEmptyAcademicCourse()
  @Local module: AcademicModuleItem = createEmptyAcademicModuleContext()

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
      Text(formatCourseText(value))
        .fontSize(15)
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .opacity(0.9)
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceBetween)
  }

  private getPageTitle(): string | Resource {
    return this.course.subject.trim().length > 0 ? this.course.subject : $r('app.string.academic_progress')
  }

  aboutToAppear(): void {
    const selectedCourse = academicProgressShareData.selectedCourse
    if (selectedCourse) {
      this.course = {
        id: selectedCourse.id,
        courseCode: selectedCourse.courseCode,
        subject: selectedCourse.subject,
        requiredCredit: selectedCourse.requiredCredit,
        earnedCredit: selectedCourse.earnedCredit,
        score: selectedCourse.score,
        passText: selectedCourse.passText,
        passed: selectedCourse.passed,
        notes: selectedCourse.notes
      }
    }

    const selectedModule = academicProgressShareData.selectedModule
    if (selectedModule) {
      this.module = {
        title: selectedModule.title,
        parentTitle: selectedModule.parentTitle,
        totalCredit: selectedModule.totalCredit,
        completedCredit: selectedModule.completedCredit,
        remainingCredit: selectedModule.remainingCredit,
        remainingSubject: selectedModule.remainingSubject,
        isTopLevel: selectedModule.isTopLevel,
        courses: []
      }
    }
  }

  build() {
    PageDestination({ title: this.getPageTitle() }) {
      Stack() {
        if (this.course.id.length == 0) {
          Column() {
            Text($r('app.string.no_course_detail'))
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

                if (this.module.title.trim().length > 0) {
                  Text(this.module.title)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .opacity(0.8)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }

                Row() {
                  Column({ space: 8 }) {
                    Text(this.course.subject)
                      .fontSize(24)
                      .fontWeight(FontWeight.Medium)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })

                    if (this.course.passText.trim().length > 0) {
                      Row({ space: 8 }) {
                        this.capsule(this.course.passText.trim(), this.course.passed)
                      }
                    }
                  }.layoutWeight(1).alignItems(HorizontalAlign.Start)

                  Text(formatCourseText(this.course.score))
                    .fontSize(38)
                    .fontWeight(FontWeight.Bold)
                    .textAlign(TextAlign.End)
                }.width('100%').justifyContent(FlexAlign.SpaceBetween)
              }
              .width('100%')
              .attributeModifier(listCardMod)
              .padding(15)
              .alignItems(HorizontalAlign.Start)
            }

            ListItem() {
              Column({ space: 10 }) {
                this.detailLine($r('app.string.course_code'), this.course.courseCode)
                this.detailLine($r('app.string.required_credit'), formatCourseMetric(this.course.requiredCredit))
                this.detailLine($r('app.string.completed_credit'), formatCourseMetric(this.course.earnedCredit))
              }
              .width('100%')
              .attributeModifier(listCardMod)
              .padding(15)
              .alignItems(HorizontalAlign.Start)
            }

            if (this.course.notes.trim().length > 0) {
              ListItem() {
                Column({ space: 8 }) {
                  Text($r('app.string.audit_remark'))
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                  Text(this.course.notes.trim())
                    .fontSize(15)
                    .opacity(0.8)
                }
                .width('100%')
                .attributeModifier(listCardMod)
                .padding(15)
                .alignItems(HorizontalAlign.Start)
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
