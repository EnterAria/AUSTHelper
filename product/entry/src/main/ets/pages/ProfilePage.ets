import { getEmptyUserProfileDetail, network, UserProfileDetail, userData } from 'core'
import { riseIn, listCardMod, pageBodyMod, pageEndOffset } from '../component/LightStyles'
import { PageDestination, pageStartOffset } from '../component/PageDestination'
import { AvatarButton } from '../component/AvatarButton'

interface ProfileRowItem {
  key: string
  label: ResourceStr
  value: string
}

function formatProfileValue(value: string): string {
  const text = (value || '').trim()
  return text.length > 0 ? text : '--'
}

@Builder
export function profilePageBuilder() {
  ProfilePage()
}

@ComponentV2
struct ProfileInfoRow {
  @Param label: ResourceStr = ''
  @Param value: string = ''

  build() {
    Row() {
      Text(this.label)
        .fontSize(16)
        .opacity(0.7)
      Text(formatProfileValue(this.value))
        .fontSize(16)
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceBetween)
  }
}

@ComponentV2
struct ProfileInfoGroup {
  @Param title: ResourceStr = ''
  @Param rows: ProfileRowItem[] = []

  build() {
    Column({ space: 10 }) {
      Text(this.title)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)

      Column({ space: 8 }) {
        ForEach(this.rows, (row: ProfileRowItem) => {
          ProfileInfoRow({
            label: row.label,
            value: row.value
          })
        }, (row: ProfileRowItem) => row.key)
      }
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .attributeModifier(listCardMod)
    .padding(15)
    .alignItems(HorizontalAlign.Start)
  }
}

@ComponentV2
struct ProfilePage {
  @Local detail: UserProfileDetail = getEmptyUserProfileDetail()
  @Local isLoading: boolean = true
  @Local isFail: boolean = false

  private getBasicRows(): ProfileRowItem[] {
    return [
      { key: 'name', label: $r('app.string.name'), value: this.detail.name },
      { key: 'englishName', label: $r('app.string.english_name'), value: this.detail.englishName },
      { key: 'gender', label: $r('app.string.gender'), value: this.detail.gender },
      { key: 'studentId', label: $r('app.string.student_id'), value: this.detail.studentId },
      { key: 'college', label: $r('app.string.college'), value: this.detail.college },
      { key: 'major', label: $r('app.string.major'), value: this.detail.major },
      { key: 'grade', label: $r('app.string.grade'), value: this.detail.grade },
      { key: 'class', label: $r('app.string.class'), value: this.detail.class }
    ]
  }

  private getStatusRows(): ProfileRowItem[] {
    return [
      { key: 'schoolSystem', label: $r('app.string.school_system'), value: this.detail.schoolSystem },
      { key: 'educationLevel', label: $r('app.string.education_level'), value: this.detail.educationLevel },
      { key: 'studyForm', label: $r('app.string.study_form'), value: this.detail.studyForm },
      { key: 'studentStatus', label: $r('app.string.student_status'), value: this.detail.studentStatus },
      { key: 'isRegistered', label: $r('app.string.is_registered'), value: this.detail.isRegistered },
      { key: 'isOnCampus', label: $r('app.string.is_on_campus'), value: this.detail.isOnCampus },
      { key: 'campus', label: $r('app.string.campus'), value: this.detail.campus },
      { key: 'enrollmentDate', label: $r('app.string.enrollment_date'), value: this.detail.enrollmentDate },
      { key: 'graduationDate', label: $r('app.string.graduation_date'), value: this.detail.graduationDate },
      { key: 'statusEffectiveDate', label: $r('app.string.status_effective_date'), value: this.detail.statusEffectiveDate }
    ]
  }

  async aboutToAppear() {
    animateToImmediately({ duration: 300, curve: Curve.Ease }, () => {
      this.isLoading = true
      this.isFail = false
    })
    const detail = await network.getUserProfileDetail()
    if (detail) {
      this.detail = detail
    } else {
      animateToImmediately({ duration: 300, curve: Curve.Ease }, () => this.isFail = true)
    }
    animateToImmediately({ duration: 300, curve: Curve.Ease }, () => this.isLoading = false)
  }

  build() {
    PageDestination({ title: $r('app.string.personal_information') }) {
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
                this.aboutToAppear()
              })
          }.transition(riseIn())
        } else {
          List({ space: 10 }) {
            ListItem() {
              Row({ space: 14 }) {
                AvatarButton({ compact: true })
                Column({ space: 6 }) {
                  Text(formatProfileValue(this.detail.name || userData.userInfo.name || ''))
                    .fontSize(24)
                    .fontWeight(FontWeight.Medium)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Row({ space: 10 }) {
                    Text(formatProfileValue(this.detail.studentId || userData.userInfo.studentId || ''))
                      .fontSize(15)
                      .opacity(0.75)
                    Text(formatProfileValue(this.detail.major || userData.userInfo.major || ''))
                      .fontSize(15)
                      .opacity(0.75)
                      .layoutWeight(1)
                      .textAlign(TextAlign.End)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }.width('100%')
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }.width('100%')
            }
            .width('100%')
            .attributeModifier(listCardMod)
            .padding(15)

            ListItem() {
              ProfileInfoGroup({
                title: $r('app.string.basic_information'),
                rows: this.getBasicRows()
              })
            }

            ListItem() {
              ProfileInfoGroup({
                title: $r('app.string.academic_status'),
                rows: this.getStatusRows()
              })
            }
          }
          .height('100%')
          .margin({ left: 16, right: 16 })
          .contentStartOffset(pageStartOffset())
          .contentEndOffset(pageEndOffset())
          .scrollBar(BarState.Off)
        }
      }
      .width('100%')
      .attributeModifier(pageBodyMod)
    }
  }
}

