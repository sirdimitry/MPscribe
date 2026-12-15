import SwiftUI
import AVFoundation

@MainActor final class Comparison: ObservableObject {
    @Published var lines = [String]()
    @Published var title = ""
    @Published var secondary: Engine?
    @Published var checks = [Int: String]()
    @Published var busy = false
    @Published var activity = WorkStatus(stage: "Сравнение")
    private var monitor: Task<Void, Never>?
    @Published var error: String?
    @Published var playing: Int?
    @Published var accepted = Set<Int>()
    @Published var originals = [Int: String]()
    private var process: Process?
    private var player: AVAudioPlayer?
    private var playbackID = UUID()

    func stopAudio() {
        playbackID = UUID()
        player?.stop()
        player = nil
        playing = nil
    }

    func cancel() {
        if let process, process.isRunning { process.terminate() }
        monitor?.cancel()
        process = nil
        busy = false
        stopAudio()
    }

    func play(_ job: Job, _ cue: Cue, _ index: Int) {
        let wasPlaying = playing == index
        stopAudio()
        guard !wasPlaying else { return }
        let id = playbackID
        playing = index
        let source = job.source
        let ffmpeg = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("ffmpeg")
        Task {
            do {
                let audio = try await Task.detached {
                    let worker = Process()
                    let pipe = Pipe()
                    worker.executableURL = ffmpeg
                    worker.arguments = ["-nostdin", "-v", "error", "-ss", String(Double(cue.start)/1000),
                                        "-i", source.path, "-t", String(Double(cue.end-cue.start)/1000),
                                        "-map", "0:a:0", "-ac", "1", "-ar", "24000", "-f", "wav", "pipe:1"]
                    worker.standardOutput = pipe
                    try worker.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    worker.waitUntilExit()
                    guard worker.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
                    return data
                }.value
                guard id == playbackID else { return }
                let sound = try AVAudioPlayer(data: audio)
                player = sound
                guard sound.play() else { throw CocoaError(.fileReadUnknown) }
                try await Task.sleep(for: .seconds(sound.duration))
                if id == playbackID { stopAudio() }
            } catch {
                if id == playbackID {
                    self.error = "Не удалось воспроизвести запись. Проверьте исходный файл."
                    stopAudio()
                }
            }
        }
    }

    func run(_ job: Job, draft: Draft, model: Engine?, premiere: URL? = nil, index: Int = -1) {
        guard !busy else { return }
        error = nil
        stopAudio()
        let worker = Process()
        let pipe = Pipe()
        let home = JobQueue.home
        let script = Bundle.main.resourceURL!.appendingPathComponent("compare.py")
        let snapshot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        worker.currentDirectoryURL = home
        worker.executableURL = home.appendingPathComponent("runtime/bin/python")
        let external = premiere == nil ? "adobe" : "premiere"
        worker.arguments = ["-B", script.path, (premiere ?? job.source).path,
                            model?.rawValue ?? external, snapshot.path, String(index)]
        worker.standardOutput = pipe
        worker.standardError = FileHandle.nullDevice
        do {
            try JSONEncoder().encode(draft).write(to: snapshot, options: .atomic)
            activity = WorkStatus(stage: premiere != nil ? "Сверка TXT" : model == nil ? "Ожидание Premiere" : "Подготовка аудио")
            monitor = WorkStatus.observe(worker) { [weak self] value in self?.activity = value }
            try worker.run()
        } catch {
            monitor?.cancel()
            try? FileManager.default.removeItem(at: snapshot)
            self.error = error.localizedDescription
            return
        }
        process = worker
        busy = true
        Task {
            let data = await Task.detached {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                worker.waitUntilExit()
                try? FileManager.default.removeItem(at: snapshot)
                return data
            }.value
            guard worker === process else { return }
            monitor?.cancel()
            process = nil
            busy = false
            guard worker.terminationStatus == 0,
                  let rows = try? JSONDecoder().decode([String].self, from: data),
                  rows.count == (index < 0 ? draft.cues.count : 1) else {
                if model == nil && premiere == nil {
                    error = "Premiere не вернул расшифровку. Проверьте доступность панели и локального языкового пакета."
                    return
                }
                error = premiere == nil ? "Проверьте исходный файл и установку модели." :
                    "Нужен TXT той же записи из Premiere с таймкодами и строками спикеров."
                return
            }
            if index < 0 {
                lines = rows
                title = model?.title ?? "Premiere Pro"
                secondary = model
                accepted.removeAll()
                originals.removeAll()
                titleForCheck.removeAll()
                checks.removeAll()
            } else if let model {
                checks[index] = rows[0]
                titleForCheck[index] = model.title
            }
        }
    }
    var titleForCheck = [Int: String]()
}

struct CompareSheet: View {
    let job: Job
    @Binding var draft: Draft
    @ObservedObject var queue: JobQueue
    @ObservedObject var session: Comparison
    @Environment(\.dismiss) var dismiss
    @State private var differencesOnly = true


    private var models: [Engine] {
        Engine.allCases.filter { $0 != .voices && $0 != job.model && queue.states[$0] == .ready }
    }

    private func importText() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.plainText]
        panel.begin { response in
            if response == .OK, let url = panel.url {
                session.run(job, draft: draft, model: nil, premiere: url)
            }
        }
    }

    private func highlighted(_ text: String, against other: String) -> AttributedString {
        guard !text.isEmpty else { return AttributedString("Нет текста") }
        let words = text.split(whereSeparator: \.isWhitespace)
        let reference = other.split(whereSeparator: \.isWhitespace)
        let changes = words.difference(from: reference)
        var marked = Set<Int>()
        for change in changes {
            if case .insert(let index, _, _) = change { marked.insert(index) }
        }
        var result = AttributedString()
        for (index, word) in words.enumerated() {
            if index > 0 { result += AttributedString(" ") }
            var part = AttributedString(String(word))
            if marked.contains(index) {
                part.inlinePresentationIntent = .stronglyEmphasized
                part.underlineStyle = .single
            }
            result += part
        }
        return result
    }

    private func option(_ title: String, _ text: String, _ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(highlighted(text, against: title == "Черновик" ? session.lines[index] : draft.cues[index].text))
                .textSelection(.enabled)
            if !text.isEmpty && text != draft.cues[index].text {
                Button("Принять вариант") {
                    session.originals[index] = draft.cues[index].text
                    draft.cues[index].text = text
                    session.accepted.insert(index)
                }.disabled(session.busy)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ index: Int) -> some View {
        let cue = draft.cues[index]
        let alternative = session.lines[index]
        let different = cue.text != alternative
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button(session.playing == index ? "Стоп" : "Слушать") { session.play(job, cue, index) }
                Text("Реплика \(index+1)").foregroundStyle(.secondary)
                if session.accepted.contains(index) {
                    Label("Принято", systemImage: "checkmark")
                } else if different {
                    Label("Расхождение", systemImage: "text.badge.minus").foregroundStyle(.orange)
                }
                Spacer()
                if let original = session.originals[index] {
                    Button("Вернуть") {
                        draft.cues[index].text = original
                        session.originals[index] = nil
                        session.accepted.remove(index)
                    }
                }
                if different {
                    Menu("Проверить фрагмент") {
                        ForEach(models.filter { $0 != session.secondary }, id: \.self) { model in
                            Button(model.title) { session.run(job, draft: draft, model: model, index: index) }
                        }
                    }.fixedSize().disabled(session.busy || !models.contains { $0 != session.secondary })
                }
            }
            HStack(alignment: .top, spacing: 20) {
                option("Черновик", cue.text, index)
                option(session.title, alternative, index)
            }
            if let third = session.checks[index] {
                option(session.titleForCheck[index] ?? "Проверка", third, index)
            }
            Divider()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Сравнение").font(.title2.bold())
                Spacer()
                if session.busy {
                    ActivityLine(status: session.activity)
                    Button("Отменить") { session.cancel() }
                } else {
                    Menu("Вторая модель") {
                        ForEach(models, id: \.self) { model in
                            Button(model.title) { session.run(job, draft: draft, model: model) }
                        }
                    }.fixedSize().disabled(models.isEmpty)
                    Button("Импорт TXT…", action: importText)
                }
                Button("Готово") { dismiss() }.keyboardShortcut(.defaultAction)
            }
            if Bundle.main.url(forResource: "adobe", withExtension: "py") != nil {
                TimelineView(.periodic(from: .now, by: 3)) { context in
                    let ready = JobQueue.home.appendingPathComponent("PremiereExchange/ready")
                    let date = try? ready.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                    let online = context.date.timeIntervalSince(date ?? .distantPast) < 10
                    HStack {
                        Button("Сравнить через Premiere") {
                            session.run(job, draft: draft, model: nil)
                        }.disabled(!online || session.busy)
                        Text(online ? "Панель доступна" : "Панель не подключена").foregroundStyle(.secondary)
                    }
                }
            }
            if let message = session.error { Text(message).foregroundStyle(.red) }
            if session.lines.isEmpty {
                ContentUnavailableView("Основа — " + job.model.title, systemImage: "rectangle.split.2x1",
                    description: Text("Выберите установленную модель или TXT из Premiere Pro для той же записи. Для работы в Premiere нужна собственная подписка Creative Cloud."))
            } else {
                let indices = draft.cues.indices.filter {
                    !differencesOnly || draft.cues[$0].text != session.lines[$0] || session.accepted.contains($0)
                }
                Toggle("Только расхождения и принятые варианты (\(indices.count))", isOn: $differencesOnly)
                Text("Границы приблизительны. Сверяйте соседние реплики. Выбор изменяет черновик, файлы сохраняются через «Экспорт».")
                    .font(.callout).foregroundStyle(.secondary)
                ScrollView {
                    LazyVStack(spacing: 16) {
                        ForEach(indices, id: \.self) { index in row(index) }
                    }
                }
            }
        }.padding(22).frame(width: 720, height: 480).onDisappear { session.cancel() }
    }
}
