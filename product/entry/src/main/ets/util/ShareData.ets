import { preferencesUtil } from "preference"
import type { AcademicCourseDetail, AcademicInfo, AcademicModuleItem } from 'core'

export const indexPathStack: NavPathStack = new NavPathStack()

export class IndexNavigation {
  split: boolean = false

  showDefault(loggedIn: boolean): void {
    if (this.split && indexPathStack.getAllPathName().length === 0) {
      indexPathStack.pushPathByName(loggedIn ? 'lessonPage' : 'loginPage', undefined)
    }
  }

  finishLoginChange(loggedIn: boolean): void {
    indexPathStack.clear(!this.split)
    this.showDefault(loggedIn)
  }
}

export const indexNavigation = new IndexNavigation()

@ObservedV2
export class SettingsData {
  @Trace language: number = 0
  @Trace autoLogin: boolean = false
  @Trace account: string = ''
  @Trace crawlerBase: string = ''

  init() {
    this.language = preferencesUtil.getPreferencesValue('aust', 'language', 0) as number
    this.autoLogin = preferencesUtil.getPreferencesValue('aust', 'autoLogin', false) as boolean
    this.account = preferencesUtil.getPreferencesValue('aust', 'account', '') as string
    this.crawlerBase = preferencesUtil.getPreferencesValue('aust', 'crawlerBase', '') as string
  }
}

export const settingsData = new SettingsData()

export class AcademicProgressShareData {
  academicInfo: AcademicInfo | undefined = undefined
  selectedModule: AcademicModuleItem | undefined = undefined
  selectedCourse: AcademicCourseDetail | undefined = undefined

  reset(): void {
    this.academicInfo = undefined
    this.selectedModule = undefined
    this.selectedCourse = undefined
  }
}

export const academicProgressShareData = new AcademicProgressShareData()
