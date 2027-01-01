import { asset } from '@kit.AssetStoreKit';
import { buffer, util } from '@kit.ArkTS';
import { preferencesUtil } from 'preference';
import { getEmptyMobileJwSession, MobileJwSession } from './MobileJwTypes';

const SESSION = 'mobileJwSession';
const PASSWORD = 'password';
const LOGIN_KEY = 'mobileJwLoginKey';

function assetKey(name: string): asset.AssetMap {
    const key: asset.AssetMap = new Map();
    key.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto('aust.mobile.' + name));
    return key;
}

function readSecret(name: string): string {
    if (!preferencesUtil.getPreferencesValue('aust', name + 'Stored', false)) {
        return '';
    }
    try {
        const query = assetKey(name);
        query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
        const results = asset.querySync(query);
        if (results.length > 0) {
            const value = results[0].get(asset.Tag.SECRET);
            if (value instanceof Uint8Array) {
                return buffer.from(value).toString('utf-8');
            }
        }
    } catch (_) {
        // A locked device can make assets temporarily unavailable.
    }
    return '';
}

export function clearSecret(name: string): void {
    preferencesUtil.delPreferencesValue('aust', name + 'Stored');
    preferencesUtil.delPreferencesValue('aust', name);
    try {
        asset.removeSync(assetKey(name));
    } catch (_) {
        // The local marker also prevents reuse if the asset was already removed.
    }
}

export function saveSecret(name: string, value: string): boolean {
    try {
        const attributes = assetKey(name);
        attributes.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED);
        attributes.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
        attributes.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(value));
        asset.addSync(attributes);
        preferencesUtil.putPreferencesValue('aust', name + 'Stored', true);
        if (!preferencesUtil.getPreferencesValue('aust', name + 'Stored', false)) {
            return false;
        }
        preferencesUtil.delPreferencesValue('aust', name);
        return true;
    } catch (_) {
        return false;
    }
}

export function loadMigratedSecret(name: string): string {
    const legacy = preferencesUtil.getPreferencesValue('aust', name, '') as string;
    if (legacy) {
        saveSecret(name, legacy);
        return legacy;
    }
    return readSecret(name);
}

export function loadMobileSession(): MobileJwSession {
    const legacy = preferencesUtil.getPreferencesValue('aust', SESSION, getEmptyMobileJwSession()) as MobileJwSession;
    const legacyPassword = preferencesUtil.getPreferencesValue('aust', PASSWORD, '') as string;
    if (legacyPassword) {
        if (preferencesUtil.getPreferencesValue('aust', 'autoLogin', false)) {
            saveSecret(PASSWORD, legacyPassword);
        } else {
            clearSecret(PASSWORD);
        }
    }
    try {
        const session = legacy.token ? legacy : JSON.parse(readSecret(SESSION) || '{}') as MobileJwSession;
        if (!session || !session.token?.trim() || !session.dynamicSecret?.trim()) {
            return getEmptyMobileJwSession();
        }
        session.campusId = session.campusId || '';
        session.currentSemesterId = session.currentSemesterId || '';
        session.bizTypeId = session.bizTypeId || '';
        if (legacy.token) {
            saveSecret(SESSION, JSON.stringify(session));
        }
        return session;
    } catch (_) {
        return getEmptyMobileJwSession();
    }
}

export function storeMobileSession(session: MobileJwSession): boolean {
    const stored = saveSecret(SESSION, JSON.stringify(session));
    if (!stored) {
        clearSecret(SESSION);
    }
    return stored;
}

export function removeMobileSession(): void {
    clearSecret(SESSION);
}

export function getAutoLoginPassword(): string {
    return readSecret(PASSWORD) || preferencesUtil.getPreferencesValue('aust', PASSWORD, '') as string;
}

export function getAutoLoginKey(): string {
    return readSecret(LOGIN_KEY);
}

export function setAutoLoginPassword(password: string, loginKey: string = ''): boolean {
    const enabled = password.length > 0 && saveSecret(PASSWORD, password)
        && (!loginKey || saveSecret(LOGIN_KEY, loginKey));
    preferencesUtil.putPreferencesValue('aust', 'autoLogin', enabled);
    if (!enabled || !loginKey) {
        clearSecret(LOGIN_KEY);
    }
    if (!enabled) {
        clearSecret(PASSWORD);
    }
    return enabled;
}
