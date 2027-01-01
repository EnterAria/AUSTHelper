import Foundation

struct Building: Identifiable {
    let id: String
    let title: String

    static func parse(_ campuses: [Record]) -> [Building] {
        campuses.flatMap { campus in
            campus.list("buildings").compactMap { item -> Building? in
                guard let id = item.text("id").nonempty, let name = item.text("name").nonempty else { return nil }
                let prefix = campus.text("name")
                return Building(id: id, title: prefix.isEmpty ? name : prefix + " · " + name)
            }
        }
    }
}

struct RoomFilters {
    let buildings: [Building]
    let periods: [Period]
    let limit: Int

    func period(_ index: Int) -> Period? { periods.first { $0.id == index } }
}

struct Room: Identifiable {
    let id: String
    let name: String
    let code: String
    let type: String
    let floor: String
    let capacity: String
    let windows: [UInt16]

    static func parse(_ days: [Record], date: String, periods: Int) throws -> [Room] {
        guard (1...24).contains(periods) else { throw ServiceError.malformed }
        let rows = days.filter { $0.text("date").isEmpty || $0.text("date") == date }.flatMap { $0.list("rooms") }
            .filter { !$0.text("room_name", "name").isEmpty && !$0.text("occupy_units").isEmpty }
        var cells = [UInt16](repeating: 0, count: rows.count * periods)
        for (index, row) in rows.enumerated() {
            for (slot, value) in row.text("occupy_units").utf16.prefix(periods).enumerated() {
                cells[index * periods + slot] = value
            }
        }
        let ok = cells.withUnsafeMutableBufferPointer { aust_room_windows($0.baseAddress, $0.count, periods) }
        guard ok else { throw ServiceError.malformed }
        return rows.enumerated().map { index, row in
            let offset = index * periods
            return Room(id: row.text("room_id", "id", "room_code", "code", "room_name", "name"),
                        name: row.text("room_name", "name"), code: row.text("room_code", "code"),
                        type: row.text("room_type", "type"), floor: row.text("floor"),
                        capacity: row.text("room_capacity", "capacity"),
                        windows: Array(cells[offset..<(offset + periods)]))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func availableThrough(from: Int, to: Int, search: String) -> Int? {
        guard from >= 1, from <= to, to <= windows.count else { return nil }
        let end = Int(windows[from - 1])
        guard end >= to, search.isEmpty || name.localizedCaseInsensitiveContains(search)
                || code.localizedCaseInsensitiveContains(search) else { return nil }
        return end
    }
}
