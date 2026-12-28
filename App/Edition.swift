import SwiftUI
import BackgroundTasks

struct Archive: Codable {
    var sources = [URL]()
    var stories = [Story]()
    var saved = Set<String>()
    var read = Set<String>()
    var failures = Set<URL>()
    var last: Date?
}

@MainActor final class Edition: ObservableObject {
    @Published var archive: Archive
    @Published var busy = false
    @Published var warning = ""
    private let file = URL.applicationSupportDirectory.appending(path:"edition.json")
    init() {
        let path = URL.applicationSupportDirectory.appending(path:"edition.json")
        archive = (try? JSONDecoder().decode(Archive.self,from:Data(contentsOf:path))) ?? Archive()
    }
    func persist() {
        do {
            try FileManager.default.createDirectory(at:URL.applicationSupportDirectory,withIntermediateDirectories:true)
            try JSONEncoder().encode(archive).write(to:file,options:.atomic)
            warning = ""
        } catch { warning = "Unable to save changes on this device." }
    }
    func merge(_ incoming: [Story]) {
        var index = Dictionary(uniqueKeysWithValues: archive.stories.map { ($0.id,$0) })
        for row in incoming { index[row.id] = row }
        var count = 0
        archive.stories = index.values.sorted { $0.date > $1.date }.filter {
            if archive.saved.contains($0.id) { return true }
            count += 1
            return count <= 1200 && archive.sources.contains($0.source)
        }
        archive.read.formIntersection(Set(archive.stories.map(\.id)))
        persist()
    }
    func add(_ raw:String) async throws {
        let value = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let url = web(value.contains("://") ? value : "https://" + value) else { throw FeedError.invalid }
        let rows = try await News.load(url,discovery:true)
        guard let source = rows.first?.source else { throw FeedError.missing }
        if !archive.sources.contains(source) { archive.sources.append(source) }
        archive.failures.remove(source)
        merge(rows)
    }
    func remove(_ source:URL) {
        archive.sources.removeAll { $0 == source }
        archive.failures.remove(source)
        merge([])
    }
    func refresh(force: Bool = false) async {
        guard !busy, !archive.sources.isEmpty else { return }
        if !force, let last = archive.last, Date().timeIntervalSince(last) < 1800, archive.failures.isEmpty { return }
        busy = true
        defer { busy = false }
        let list = archive.sources
        for start in stride(from:0,to:list.count,by:4) {
            if Task.isCancelled { return }
            await withTaskGroup(of:(URL,[Story]?).self) { group in
                for url in list.dropFirst(start).prefix(4) {
                    group.addTask { (url,try? await News.load(url,discovery:false)) }
                }
                var incoming = [Story]()
                for await (url,rows) in group where archive.sources.contains(url) && !Task.isCancelled {
                    if let rows { incoming += rows; archive.failures.remove(url) }
                    else { archive.failures.insert(url) }
                }
                merge(incoming)
            }
        }
        if !Task.isCancelled && archive.sources.contains(where:{ !archive.failures.contains($0) }) {
            archive.last = Date()
            persist()
        }
    }
}

@main struct MYnewsApp: App {
    @StateObject private var edition = Edition()
    @Environment(\.scenePhase) private var phase
    static let taskID = "com.rookiei1.mynews.refresh"
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier:taskID)
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for:now)
        let target = calendar.date(byAdding:.hour,value:6,to:today)!
        request.earliestBeginDate = target > now ? target : calendar.date(byAdding:.day,value:1,to:target)
        do { try BGTaskScheduler.shared.submit(request) }
        catch { print("Background refresh unavailable: \(error.localizedDescription)") }
    }
    var body: some Scene {
        WindowGroup {
            Paper().environmentObject(edition).tint(.primary)
                .task { await edition.refresh() }
                .onChange(of:phase) { _, state in
                    if state == .active { Task { await edition.refresh() } }
                    if state == .background { Self.schedule() }
                }
        }
        .backgroundTask(.appRefresh(Self.taskID)) {
            await Self.schedule()
            await edition.refresh(force:true)
        }
    }
}
