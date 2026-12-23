import Foundation
import Combine

enum Engine: String, CaseIterable, Codable {
    case giga, e2e, whisper, parakeet, voices
    var title: String {
        switch self {
        case .voices: return "Разделение голосов"
        case .e2e: return "GigaAM v4 E2E"
        case .giga: return "GigaAM v4"
        case .whisper: return "Whisper Turbo · RU"
        case .parakeet: return "Parakeet v3"
        }
    }
}

struct Job: Identifiable, Codable {
    var id = UUID()
    let source: URL
    let folder: URL
    let model: Engine
    var remote: LinkChoice?
    var voices: Bool?
    var output: URL?
    var failure: String?
    var running = false
    var pending: Bool { !running && output == nil && failure == nil }

}

enum Installation: String {
    case checking = "Проверка SHA-256"
    case absent = "Нужна загрузка"
    case downloading = "Загрузка и проверка"
    case ready = "Установлена"
    case failed = "Ошибка загрузки"
}

@MainActor final class JobQueue: ObservableObject {
    static let home = URL.applicationSupportDirectory.appendingPathComponent("MPScribe")
    private let file = home.appendingPathComponent("queue.json")
    @Published private(set) var jobs: [Job] = []
    @Published var selection = Set<UUID>()
    @Published var warning: String?
    @Published var states: [Engine: Installation] = [:]
    @Published var activity = WorkStatus(stage: "Подготовка")
    private var monitor: Task<Void, Never>?
    private var active: Process?
    private var cancelling = false
    private var disabled = false

    init() {
        do {
            try FileManager.default.createDirectory(at: Self.home, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                jobs = try JSONDecoder().decode([Job].self, from: Data(contentsOf: file))
                for i in jobs.indices where jobs[i].running {
                    jobs[i].running = false
                    jobs[i].failure = "Прервано при закрытии. Проверьте папку экспорта перед повтором."
                }
                selection = Set(jobs.prefix(1).map(\.id))
                save()
            }
        } catch {
            disabled = true
            warning = "Не удалось восстановить очередь. " + error.localizedDescription
        }
        for model in Engine.allCases {
            install(model, check: !UserDefaults.standard.bool(forKey: "download." + model.rawValue))
        }
    }

    // Keep atomic snapshots in order even if a batch finishes during a write.
    private let writer = DispatchQueue(label: "MPScribe.queue.writer", qos: .utility)

    func finishWrites() { writer.sync {} }

    private func save() {
        guard !disabled else { return }
        writer.async { [jobs, file, weak self] in
            do {
                try JSONEncoder().encode(jobs).write(to: file, options: [.atomic])
            } catch {
                let message = error.localizedDescription
                Task { @MainActor in self?.warning = message }
            }
        }
    }

    private func worker(_ script: String, _ arguments: [String]) -> Process {
        let process = Process()
        process.currentDirectoryURL = Self.home
        Runtime.configure(process)
        let path = Bundle.main.resourceURL!.appendingPathComponent(script).path
        process.arguments = ["-B", path] + arguments
        return process
    }

    func install(_ model: Engine, check: Bool = false) {
        guard states[model] != .downloading, states[model] != .checking else { return }
        let key = "download." + model.rawValue
        if !check { UserDefaults.standard.set(true, forKey: key) }
        states[model] = check ? .checking : .downloading
        let process = worker("models.py", [model.rawValue, check ? "check" : "install"])
        process.terminationHandler = { process in
            Task { @MainActor in
                let code = process.terminationStatus
                self.states[model] = code == 0 ? .ready : (check && code == 2 ? .absent : .failed)
                if code == 0 { UserDefaults.standard.removeObject(forKey: key) }
                self.advance()
            }
        }
        do { try process.run() }
        catch {
            states[model] = .failed
            warning = "Проверьте установку движка MPScribe. " + error.localizedDescription
        }
    }

    func add(_ files: [URL], model: Engine, folder: String) {
        guard !disabled else { return }
        let accepted = files.filter { $0.isFileURL && !$0.hasDirectoryPath }.map { url in
            let directory = folder.isEmpty ? url.deletingLastPathComponent() : URL(fileURLWithPath: folder)
            let job = Job(source: url, folder: directory, model: model, voices: UserDefaults.standard.bool(forKey: "voicesEnabled"))
            return job
        }
        enqueue(accepted)
    }

    private func enqueue(_ accepted: [Job]) {
        guard let first = accepted.first else { return }
        jobs.append(contentsOf: accepted)
        selection = [first.id]
        save()
        advance()
    }

    func addLinks(_ choices: [LinkChoice], model: Engine, folder: String) {
        guard !disabled else { return }
        let directory = folder.isEmpty ? URL.documentsDirectory.appendingPathComponent("MPScribe") : URL(fileURLWithPath: folder)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            warning = error.localizedDescription
            return
        }
        let accepted = choices.map { choice in
            let id = UUID()
            let source = Self.home.appendingPathComponent("media").appendingPathComponent(id.uuidString)
                .appendingPathComponent(choice.name)
            let job = Job(id: id, source: source, folder: directory, model: model, remote: choice,
                          voices: UserDefaults.standard.bool(forKey: "voicesEnabled"))
            return job
        }
        enqueue(accepted)
    }

    func remove() {
        jobs.removeAll { selection.contains($0.id) && !$0.running }
        selection = selection.intersection(jobs.map(\.id))
        save()
    }

    func cancel(_ job: Job) {
        guard let i = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        if jobs[i].running, let active, active.isRunning {
            cancelling = true
            active.terminate()
        } else if jobs[i].pending {
            jobs[i].failure = "Отменено"
            save()
        }
    }

    func retry(_ job: Job) {
        guard let i = jobs.firstIndex(where: { $0.id == job.id && $0.failure != nil }) else { return }
        jobs[i].failure = nil
        save()
        advance()
    }

    private func advance() {
        guard !disabled, active == nil,
              let index = jobs.firstIndex(where: { $0.pending && states[$0.model] == .ready && ($0.voices != true || states[.voices] == .ready) }) else { return }
        jobs[index].running = true
        save()
        let job = jobs[index]
        let process = worker("transcribe.py", [job.source.path, job.folder.path, job.model.rawValue, job.id.uuidString, job.voices == true ? "1" : "0"])
        if let remote = job.remote {
            do {
                let request = Self.home.appendingPathComponent(job.id.uuidString + ".request")
                try JSONEncoder().encode(remote).write(to: request, options: .atomic)
                process.arguments?.append(request.path)
            } catch {
                finish(job, 1, error.localizedDescription)
                return
            }
        }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        activity = WorkStatus(stage: "Подготовка")
        monitor = WorkStatus.observe(process) { [weak self] value in
            guard self?.active === process else { return }
            self?.activity = value
        }
        active = process
        do {
            try process.run()
            Task.detached {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let message = String(decoding: data, as: UTF8.self)
                await self.finish(job, process.terminationStatus, message)
            }
        } catch { finish(job, 1, error.localizedDescription) }
    }

    private func finish(_ job: Job, _ code: Int32, _ message: String) {
        guard let i = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        jobs[i].running = false
        if code == 0, let path = message.split(separator: "\n").last,
           FileManager.default.fileExists(atPath: String(path)) {
            jobs[i].output = URL(fileURLWithPath: String(path))
        } else if cancelling {
            jobs[i].failure = "Отменено"
        } else {
            jobs[i].failure = message.isEmpty ? "Не удалось создать TXT" : String(message.suffix(600))
        }
        if job.remote != nil {
            try? FileManager.default.removeItem(at: Self.home.appendingPathComponent(job.id.uuidString + ".request"))
        }
        monitor?.cancel()
        active = nil
        cancelling = false
        save()
        advance()
    }
}
