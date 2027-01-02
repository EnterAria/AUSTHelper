import SwiftUI

struct RoomsView: View {
    @Environment(CampusModel.self) private var model
    @State private var filters: RoomFilters?
    @State private var building = ""
    @State private var day = CampusTime.calendar.startOfDay(for: Date())
    @State private var from = 1
    @State private var to = 2
    @State private var search = ""
    @State private var rooms: [Room]?
    @State private var error: String?
    @State private var request = UUID()

    private var query: String { building + "|" + CampusTime.dateKey(day) }

    var body: some View {
        Group {
            if !model.academic.signedIn { SignInPrompt(service: .academic) }
            else if let filters {
                List {
                    Section {
                        DatePicker("日期", selection: $day, in: dateRange, displayedComponents: .date)
                        Picker("教学楼", selection: $building) {
                            ForEach(filters.buildings) { Text($0.title).tag($0.id) }
                        }
                        Picker("从", selection: $from) {
                            ForEach(1...filters.limit, id: \.self) { value in
                                Text("第 \(value) 节  \(filters.period(value)?.start ?? "")").tag(value)
                            }
                        }
                        .onChange(of: from) { if to < from { to = from } }
                        Picker("到", selection: $to) {
                            ForEach(from...filters.limit, id: \.self) { value in
                                Text("第 \(value) 节  \(filters.period(value)?.end ?? "")").tag(value)
                            }
                        }
                    }
                    results(filters)
                }
                .scrollDismissesKeyboard(.interactively)
                .task(id: query) { await loadRooms() }
                .refreshable { await loadRooms() }
            } else if let error { RetryView(error: error, retry: load) }
            else { ProgressView() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea(.container))
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.academic.signedIn {
                PinnedSearchField(prompt: "教室名称或编号", text: $search)
            }
        }
        .navigationTitle("空教室")
        .navigationBarTitleDisplayMode(.inline)
        .campusTitleBar()
        .task(id: model.academic.signedIn) { await load() }
    }

    private var dateRange: ClosedRange<Date> {
        let today = CampusTime.calendar.startOfDay(for: Date())
        return today...CampusTime.offset(today, days: 6)
    }

    @ViewBuilder private func results(_ filters: RoomFilters) -> some View {
        if let error {
            RetryView(error: error, retry: loadRooms)
        } else if let rooms {
            let matches = rooms.compactMap { room -> (Room, Int)? in
                guard let end = room.availableThrough(from: from, to: to, search: search.trimmed) else { return nil }
                return (room, end)
            }
            Section("可用教室 · \(matches.count)") {
                if matches.isEmpty { ContentUnavailableView("没有符合条件的教室", systemImage: "building.2") }
                ForEach(matches, id: \.0.id) { room, end in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(room.name).font(.headline)
                        let parts = [room.floor.isEmpty ? "" : room.floor + " 楼",
                                     room.capacity.isEmpty ? "" : room.capacity + " 座", room.type]
                        Text(parts.filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline).foregroundStyle(.secondary)
                        Label("可用至第 \(end) 节  \(filters.period(end)?.end ?? "")", systemImage: "clock")
                            .font(.subheadline.bold()).foregroundStyle(.tint)
                    }.padding(.vertical, 4)
                }
            }
        } else { ProgressView("正在查询…") }
    }

    private func load() async {
        guard model.academic.signedIn else { return }
        error = nil
        do {
            let result = try await model.academic.perform { try await MobileAPI(session: $0).roomFilters() }
            building = result.buildings.first?.id ?? ""
            from = 1
            to = min(2, result.limit)
            filters = result
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func loadRooms() async {
        guard let filters, !building.isEmpty else { return }
        let date = CampusTime.dateKey(day)
        let buildingID = building
        let id = UUID()
        request = id
        rooms = nil
        error = nil
        do {
            let result = try await model.academic.perform {
                try await MobileAPI(session: $0).rooms(date: date, building: buildingID, limit: filters.limit)
            }
            if id == request { rooms = result }
        } catch {
            if request == id, !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}
