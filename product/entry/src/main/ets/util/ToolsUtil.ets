import { promptAction } from "@kit.ArkUI"
import { pasteboard } from "@kit.BasicServicesKit"
import { Context } from "@kit.AbilityKit"
import { i18n } from "@kit.LocalizationKit"
export { HHMMToMilliseconds } from 'core'

export function showToast(res: ResourceStr) {
  try {
    promptAction.showToast({
      message: res,
      duration: 2000
    })
  } catch {
    // 页面已销毁时不再重试。
  }
}

export function copyText(text: string | undefined) {
  if (text) {
    const pasteboardData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text)
    const systemPasteboard = pasteboard.getSystemPasteboard()
    systemPasteboard.setData(pasteboardData).then(() => {
      showToast($r('app.string.copied'))
    }).catch(() => {
      showToast($r('app.string.copy_failed'))
    })
  }
}

export function getAcademicTerm(): string[] {
  const date = new Date();
  const year = date.getFullYear();
  const month = date.getMonth() + 1; // 月份从0开始，需+1

  let startYear: number;
  let endYear: number;
  let term: number;

  if (month >= 8) { // 8月-12月
    startYear = year;
    endYear = year + 1;
    term = 1; // 第一学期
  } else if (month >= 2) { // 2月-7月
    startYear = year - 1;
    endYear = year;
    term = 2; // 第二学期
  } else { // 1月
    startYear = year - 1;
    endYear = year;
    term = 1; // 第一学期
  }

  return [`${startYear}-${endYear}`, term.toString()]
}

export function getGreeting(context: Context | undefined, now: number): string {
  const hours = new Date(now).getHours()
  let res = $r('app.string.good_afternoon')
  if (hours >= 18 || hours < 5) {
    res = $r('app.string.good_night')
  } else if (hours < 11) {
    res = $r('app.string.good_morning')
  } else if (hours < 14) {
    res = $r('app.string.good_noon')
  }
  return context?.resourceManager.getStringSync(res.id) ?? ''
}

export function setLanguage(index: number) {
  const language: string[] = ['default', 'zh-CN', 'en-US', 'ru']
  try {
    i18n.System.setAppPreferredLanguage(language[index]);
    if (index == 0) {
      i18n.System.setAppPreferredLanguage(i18n.System.getSystemLanguage())
    }
  } catch {
  }
}

export function getCurrentWeekdayText(context: Context | undefined, now: number = Date.now()): string {
  const weekdays = context?.resourceManager.getStringSync($r('app.string.weekday_string').id) ?? ''
  return weekdays.split('/')[(new Date(now).getDay() + 6) % 7] || ''
}