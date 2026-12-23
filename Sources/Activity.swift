import SwiftUI

struct WorkStatus: Codable, Equatable {
    var stage: String
    var fraction: Double?
    var duration: Double?

    static func clock(_ seconds: Double) -> String {
        let n = Int(max(0, seconds).rounded())
        return String(format: "%d:%02d", n / 60, n % 60)
    }

    @MainActor static func observe(_ worker: Process, update: @escaping @MainActor (WorkStatus) -> Void) -> Task<Void, Never> {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var env = worker.environment ?? ProcessInfo.processInfo.environment
        env["MPSCRIBE_PROGRESS"] = path.path
        worker.environment = env
        return Task.detached(priority: .utility) {
            defer { try? FileManager.default.removeItem(at: path) }
            var last: WorkStatus?
            while !Task.isCancelled {
                if let data = try? Data(contentsOf: path),
                   let state = try? JSONDecoder().decode(Self.self, from: data), state != last {
                    last = state
                    if !Task.isCancelled { await update(state) }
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
                if let total = status.duration {
                    Text("Обработано " + WorkStatus.clock(total * value) + " · осталось " + WorkStatus.clock(total * (1 - value)))
                        .monospacedDigit().lineLimit(1)
                }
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
                ViewThatFits(in: .horizontal) {
                    ActivityLine(status: queue.activity).fixedSize()
                    ActivityLine(status: WorkStatus(stage: queue.activity.stage, fraction: queue.activity.fraction)).fixedSize()
                    Text(queue.activity.stage).lineLimit(1)
                }.layoutPriority(1)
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
