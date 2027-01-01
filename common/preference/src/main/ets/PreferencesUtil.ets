import lazy preferences from '@ohos.data.preferences'
import { Context } from '@ohos.abilityAccessCtrl'

class PreferencesUtil {
  private prefMap: Map<string, preferences.Preferences> = new Map<string, preferences.Preferences>()
  private context: Context|undefined = undefined
  
  init(context: Context){
    this.context = context
  }

  putPreferencesValue(name: string, key: string, value: preferences.ValueType) {
    try {
      if (!this.prefMap.has(name)) {
        this.prefMap.set(name, preferences.getPreferencesSync(this.context, { name: name }))
      }
      this.prefMap.get(name)?.putSync(key, value)
      this.prefMap.get(name)?.flushSync()
    } catch(err) {
      console.error('testTAG', 'putPreferencesValue', JSON.stringify(err))
    }
  }

  getPreferencesValue(name: string, key: string, defaultValue: preferences.ValueType) {
    try {
      if (!this.prefMap.has(name)) {
        this.prefMap.set(name, preferences.getPreferencesSync(this.context, { name: name }))
      }
      let value = this.prefMap.get(name)?.getSync(key, defaultValue)
      return value!
    } catch (e) {
      console.error('testTAG', 'getPreferencesValue', JSON.stringify(e))
      return defaultValue
    }
  }

  reloadPreferences(name: string) {
    if (!this.context) {
      return
    }
    try {
      preferences.removePreferencesFromCacheSync(this.context, name);
      this.prefMap.set(name, preferences.getPreferencesSync(this.context, { name: name }))
    } catch {
    }
  }

  delPreferencesValue(name: string, key: string) {
    if (!this.context) {
      return
    }
    try {
      if (!this.prefMap.has(name)) {
        this.prefMap.set(name, preferences.getPreferencesSync(this.context, { name: name }))
      }
      this.prefMap.get(name)?.deleteSync(key)
      this.prefMap.get(name)?.flushSync()
    } catch (e) {
    }
  }

  delPreferences(name: string) {
    if (!this.context) {
      return
    }
    try {
      this.prefMap.delete(name)
      preferences.deletePreferences(this.context, name)
    } catch (e) {
    }
  }
}

export const preferencesUtil = new PreferencesUtil()


