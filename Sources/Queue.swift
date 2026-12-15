import Foundation
import Combine

enum Engine: String, CaseIterable {
    case giga, whisper, parakeet
    var title: String {
        switch self {
        case .giga: return "GigaAM v4"
        case .whisper: return "Whisper Turbo · RU"
        case .parakeet: return "Parakeet v3"
        }
    }
}

struct Job: Identifiable {
    let id = UUID()
    let source: URL
    let folder: URL
    let model: Engine
    var output: URL?
    var failure: String?
    var running = false
    var pending: Bool { !running && output == nil && failure == nil }

    func execute() throws -> URL {
        let root = Bundle.main.bundleURL.deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("benchmarks")
        let worker = Process()
        worker.currentDirectoryURL = root
        worker.executableURL = root.appendingPathComponent(".venv/bin/python")
        let script = Bundle.main.resourceURL!.appendingPathComponent("transcribe.py")
        worker.arguments = [script.path, source.path, folder.path, model.rawValue]
        let pipe = Pipe()
        worker.standardOutput = pipe
        worker.standardError = pipe
        try worker.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        worker.waitUntilExit()
        let message = String(decoding: data, as: UTF8.self)
        guard worker.terminationStatus == 0, let path = message.split(separator: "\n").last,
              FileManager.default.fileExists(atPath: String(path)) else {
            throw NSError(domain: "MPScribe", code: 1, userInfo: [
                NSLocalizedDescriptionKey: message.isEmpty ? "Не удалось создать TXT" : message
            ])
        }
        return URL(fileURLWithPath: String(path))
    }
}

@MainActor final class JobQueue: ObservableObject {
    @Published var jobs: [Job] = []
    @Published var selection = Set<UUID>()

    func add(_ files: [URL], model: Engine, folder: String) {
        for url in files where url.isFileURL && !url.hasDirectoryPath {
            let directory = folder.isEmpty ? url.deletingLastPathComponent() : URL(fileURLWithPath: folder)
            jobs.append(Job(source: url, folder: directory, model: model))
            selection = [jobs.last!.id]
        }
        advance()
    }

    func remove() {
        jobs.removeAll { selection.contains($0.id) && !$0.running }
        selection = selection.intersection(jobs.map(\.id))
    }

    private func advance() {
        guard !jobs.contains(where: \.running), let index = jobs.firstIndex(where: \.pending) else { return }
        jobs[index].running = true
        let job = jobs[index]
        Task {
            let result = await Task.detached { Result { try job.execute() } }.value
            guard let idx = jobs.firstIndex(where: { $0.id == job.id }) else { return }
            jobs[idx].running = false
            switch result {
            case .success(let url): jobs[idx].output = url
            case .failure(let error): jobs[idx].failure = error.localizedDescription
            }
            advance()
        }
    }
}
