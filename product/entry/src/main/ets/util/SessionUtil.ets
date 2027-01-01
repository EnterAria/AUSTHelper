import { webview } from '@kit.ArkWeb'
import { getEmptyUserInfo, userData } from 'core'
import { preferencesUtil } from 'preference'

export const AUST_WEBVPN_PORTAL: string = 'https://vpn.aust.edu.cn'

export const AUST_COOKIE_URLS: string[] = [
  'https://vpn.aust.edu.cn',
  'https://jwgl.aust.edu.cn',
  'http://jwgl.aust.edu.cn',
  'https://authserver.aust.edu.cn'
]

export class SessionUtil {
  static splitCookiePairs(raw: string): string[] {
    const pairs: string[] = []
    const parts = (raw || '').split(';')
    for (let i = 0; i < parts.length; i++) {
      const seg = (parts[i] || '').trim()
      if (!seg) continue
      const eq = seg.indexOf('=')
      if (eq <= 0) continue
      const key = seg.substring(0, eq).trim()
      const val = seg.substring(eq + 1).trim()
      if (!key || !val) continue
      pairs.push(`${key}=${val}`)
    }
    return pairs
  }

  static mergeCookieStrings(rawList: string[]): string {
    const map = new Map<string, string>()
    for (let i = 0; i < rawList.length; i++) {
      const pairs = SessionUtil.splitCookiePairs(rawList[i] || '')
      for (let j = 0; j < pairs.length; j++) {
        const kv = pairs[j]
        const eq = kv.indexOf('=')
        if (eq > 0) {
          const key = kv.substring(0, eq)
          map.set(key, kv)
        }
      }
    }
    return Array.from(map.values()).join('; ')
  }

  static saveCookies(raw: string): string {
    const merged = SessionUtil.mergeCookieStrings([raw])
    if (merged.length === 0) return ''
    preferencesUtil.putPreferencesValue('aust', 'cookies', merged)
    userData.cookies = merged
    SessionUtil.applyCookiesToWeb(merged)
    return merged
  }

  static restoreCookiesFromWeb(): string {
    const candidates: string[] = []
    try {
      const stored = preferencesUtil.getPreferencesValue('aust', 'cookies', '') as string
      if (stored && stored.trim().length > 0) candidates.push(stored)
    } catch (_) {
    }
    if (userData.cookies && userData.cookies.trim().length > 0) {
      candidates.push(userData.cookies)
    }
    for (let i = 0; i < AUST_COOKIE_URLS.length; i++) {
      try {
        const c = webview.WebCookieManager.fetchCookieSync(AUST_COOKIE_URLS[i])
        if (c && c.trim().length > 0) candidates.push(c)
      } catch (_) {
      }
    }
    const merged = SessionUtil.mergeCookieStrings(candidates)
    if (merged.length > 0) {
      preferencesUtil.putPreferencesValue('aust', 'cookies', merged)
      userData.cookies = merged
      SessionUtil.applyCookiesToWeb(merged)
    }
    return merged
  }

  static applyCookiesToWeb(raw: string): void {
    const pairs = SessionUtil.splitCookiePairs(raw)
    if (pairs.length === 0) return
    for (let i = 0; i < AUST_COOKIE_URLS.length; i++) {
      for (let j = 0; j < pairs.length; j++) {
        try {
          webview.WebCookieManager.configCookieSync(AUST_COOKIE_URLS[i], pairs[j])
        } catch (_) {
        }
      }
    }
  }

  static clearSession(): void {
    preferencesUtil.delPreferencesValue('aust', 'cookies')
    preferencesUtil.delPreferencesValue('aust', 'userInfo')
    preferencesUtil.delPreferencesValue('aust', 'eamsBase')
    preferencesUtil.delPreferencesValue('aust', 'courseTableIds')
    preferencesUtil.delPreferencesValue('aust', 'courseTableSemesterId')
    preferencesUtil.delPreferencesValue('aust', 'courseTableHtml')
    preferencesUtil.delPreferencesValue('aust', 'courseTableHtmlRaw')
    preferencesUtil.delPreferencesValue('aust', 'courseTableHtmlMeta')
    userData.cookies = ''
    userData.userInfo = getEmptyUserInfo()
  }
}
