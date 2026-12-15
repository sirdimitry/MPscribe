import SwiftUI

struct WorkStatus: Codable, Equatable {
    var stage: String
    var fraction: Double?

    @MainActor static func observe(_ worker: Process, update: @escaping @MainActor (WorkStatus) -> Void) -> Task<Void, Never> {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var env = worker.environment ?? ProcessInfo.processInfo.environment
        env["MPSCRIBE_PROGRESS"] = path.path
        worker.environment = env
        return Task {
            defer { try? FileManager.default.removeItem(at: path) }
            var last: WorkStatus?
            while !Task.isCancelled {
                if let data = try? Data(contentsOf: path),
                   let state = try? JSONDecoder().decode(Self.self, from: data), state != last {
                    last = state
                    update(state)
                }
                do { try await Task.sleep(for: .milliseconds(200)) }
                catch { break }
            }
        }
    }
}

struct ActivityLine: View {
    let status: WorkStatus
    var body: some View {
        HStack(spacing: 10) {
            Text(status.stage).lineLimit(1)
            if let value = status.fraction {
                ProgressView(value: value).frame(width: 120)
                Text(value, format: .percent.precision(.fractionLength(0))).monospacedDigit()
            } else {
                ProgressView().progressViewStyle(.linear).frame(width: 120)
            }
        }.accessibilityElement(children: .combine)
    }
}

struct QueueFooter: View {
    @ObservedObject var queue: JobQueue
    var body: some View {
        HStack(spacing: 12) {
            if let job = queue.jobs.first(where: \.running) {
                Text(job.source.lastPathComponent).lineLimit(1).truncationMode(.middle)
                Spacer()
                ActivityLine(status: queue.activity)
            } else if let model = Engine.allCases.first(where: { queue.states[$0] == .downloading || queue.states[$0] == .checking }) {
                Text(model.title)
                ActivityLine(status: WorkStatus(stage: queue.states[model]?.rawValue ?? "Проверка"))
            } else if queue.jobs.contains(where: \.pending) {
                Text("Ожидание модели")
            } else {
                Text(queue.jobs.isEmpty ? "Готово к работе" : "Готово · \(queue.jobs.filter { $0.output != nil }.count) из \(queue.jobs.count)")
            }
            Spacer(minLength: 0)
            let pending = queue.jobs.filter(\.pending).count
            if pending > 0 { Text("В очереди · \(pending)") }
            let errors = queue.jobs.filter { $0.failure != nil && $0.failure != "Отменено" }.count
            if errors > 0 { Label("Ошибок · \(errors)", systemImage: "exclamationmark.triangle") }
        }
        .font(.callout).padding(.horizontal, 16).frame(height: 34)
        .background(.bar)
    }
}
