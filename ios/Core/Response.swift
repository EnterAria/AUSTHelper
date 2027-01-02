import Foundation

enum ServiceError: LocalizedError {
    case malformed, expired, missingKey, noSemester, storage
    case rejected(String)

    var errorDescription: String? {
        switch self {
        case .malformed: return NSLocalizedString("服务返回的数据不完整，请稍后刷新。", comment: "")
        case .expired: return NSLocalizedString("登录已过期，请重新登录。", comment: "")
        case .missingKey: return NSLocalizedString("首次登录请填写获授权的教务接口密钥。", comment: "")
        case .noSemester: return NSLocalizedString("教务系统暂未提供当前学期。", comment: "")
        case .storage: return NSLocalizedString("无法访问钥匙串，请解锁设备后重试。", comment: "")
        case .rejected(let message): return message.isEmpty ? NSLocalizedString("请求未成功，请稍后重试。", comment: "") : message
        }
    }
}

// Both services use strings and JSON numbers interchangeably, including for IDs.
// Keep the dynamic representation at the wire boundary.
struct Record {
    private let values: [String: Any]

    init(_ values: [String: Any]) {
        self.values = values
    }

    static func object(_ data: Data) throws -> Record {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ServiceError.malformed
        }
        return Record(object)
    }

    static func array(_ data: Data) throws -> [Record] {
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw ServiceError.malformed
        }
        return rows.map(Record.init)
    }

    func text(_ keys: String...) -> String {
        for key in keys {
            if let number = values[key] as? NSNumber { return number.stringValue }
            if let value = values[key] as? String, !value.trimmed.isEmpty { return value.trimmed }
        }
        return ""
    }

    func rawText(_ key: String) -> String? { values[key] as? String }
    func int(_ key: String) -> Int { Int(text(key)) ?? 0 }
    func number(_ key: String) -> Double { Double(text(key)).flatMap { $0.isFinite ? $0 : nil } ?? 0 }
    func bool(_ key: String) -> Bool? {
        switch text(key).lowercased() {
        case "true", "1": return true
        case "false", "0": return false
        default: return nil
        }
    }

    func child(_ key: String) -> Record? { (values[key] as? [String: Any]).map(Record.init) }
    func list(_ key: String) -> [Record] { (values[key] as? [[String: Any]] ?? []).map(Record.init) }
    func requireList(_ key: String) throws -> [Record] {
        guard values[key] is [[String: Any]] else { throw ServiceError.malformed }
        return list(key)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var nonempty: String? { isEmpty ? nil : self }
}

extension Double {
    var compact: String { formatted(.number.precision(.fractionLength(0...2))) }
}
