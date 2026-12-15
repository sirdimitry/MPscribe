import SwiftUI

@main struct MPScribe: App {
    @StateObject private var playback = Playback()
    @StateObject private var queue = JobQueue()
    @AppStorage("engine") var model = Engine.giga
    @AppStorage("outputDirectory") var folder = ""

    @State private var showModels = false
    @State private var showLinks = false
    @State private var inspectPaste = false
    @State private var linkInput = ""

    func addLinks() { showLinks = true }

    func addFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.begin { response in
            if response == .OK { queue.add(panel.urls, model: model, folder: folder) }
        }
    }

    var body: some Scene {
        Window("MPScribe", id: "main") {
            NavigationSplitView {
                List(queue.jobs, selection: $queue.selection) { job in
                    HStack {
                        if job.running {
                            Image(systemName: "waveform")
                        } else {
                            Image(systemName: job.pending ? "clock" : job.output == nil ? "exclamationmark.triangle" : "checkmark.circle")
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(job.source.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 0)
                                PlayControl(job: job, queue: queue)
                            }
                            if job.remote != nil && (job.pending || (job.running && (queue.activity.stage.hasPrefix("Загрузка ·") || ["Подготовка", "Проверка ссылки", "Загрузка"].contains(queue.activity.stage)))) {
                                let fraction = job.running ? queue.activity.fraction : nil
                                HStack(spacing: 6) {
                                    ProgressView(value: fraction ?? 0)
                                        .tint(queue.selection.contains(job.id) ? Color.primary : Color.blue)
                                        .accessibilityLabel("Загрузка файла")
                                    if let fraction {
                                        Text(fraction, format: .percent.precision(.fractionLength(0)))
                                            .font(.caption).monospacedDigit()
                                    }
                                }
                            }
                            if playback.current == job.id {
                                TimelineView(.periodic(from: .now, by: 0.15)) { _ in
                                    let total = playback.duration
                                    let elapsed = Double(playback.milliseconds) / 1000
                                    ProgressView(value: min(1, elapsed / max(total, 0.001)))
                                        .tint(queue.selection.contains(job.id) ? Color.primary : Color.blue)
                                        .accessibilityLabel("Позиция воспроизведения")
                                }
                            }
                            Text(job.model.title + " · " + (job.running ? queue.activity.stage : status(job))).font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 5)
                }
                .onKeyPress(.space, phases: .down) { press in
                    guard press.modifiers.isEmpty, queue.selection.count == 1,
                          let job = queue.jobs.first(where: { queue.selection.contains($0.id) }),
                          job.available else { return .ignored }
                    playback.toggle(job)
                    return .handled
                }
                .onDeleteCommand { queue.remove() }
                .navigationTitle("Очередь")
                .navigationSplitViewColumnWidth(min: 220, ideal: 265)
            } detail: {
                Group {
                    if let job = queue.jobs.first(where: { queue.selection.contains($0.id) }) {
                        VStack {
                            Transcript(job: job, queue: queue).id(job.id)
                            if job.failure != nil {
                                Button("Повторить") { queue.retry(job) }
                            } else if job.output == nil {
                                if job.pending, let missing = [job.model, job.voices == true ? Engine.voices : job.model].first(where: { queue.states[$0] != .ready }) {
                                    Button(missing.title + " · " + (queue.states[missing]?.rawValue ?? "Проверка")) { showModels = true }
                                }
                                Button("Отменить") { queue.cancel(job) }
                            }
                        }
                    } else {
                        ContentUnavailableView {
                            Label("Перетащите аудио или видео", systemImage: "waveform")
                        } description: {
                            Text(folder.isEmpty ? "TXT сохранится рядом с записью" : "Папка для TXT — " + folder)
                        } actions: {
                            Button("Выбрать файлы", action: addFiles).buttonStyle(.borderedProminent)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toolbar {
                    Button(action: { showModels = true }) {
                        Label("Модели", systemImage: "square.stack.3d.up")
                    }.help("Модели и загрузки")
                    Picker("Модель для новых файлов", selection: $model) {
                        ForEach(Engine.allCases.filter { $0 != .voices }, id: \.self) { Text($0.title).tag($0) }
                    }.labelsHidden().pickerStyle(.menu)
                    Button(action: addLinks) { Label("Добавить ссылки", systemImage: "link") }
                        .help("Вставить ссылку — ⌘V · Открыть список — ⌘L")
                    Button(action: addFiles) { Label("Добавить файлы", systemImage: "plus") }
                }
            }
            .environmentObject(playback)
            .onChange(of: queue.selection) { _, selected in
                if let id = playback.current, selected != [id] { playback.stop() }
            }
            .onDisappear { playback.stop() }
            .background(LinkPaste { links in
                linkInput = links
                inspectPaste = true
                showLinks = true
            })
            .sheet(isPresented: $showLinks, onDismiss: { inspectPaste = false }) {
                LinkSheet(queue: queue, model: model, folder: folder, input: $linkInput, inspectPaste: inspectPaste)
            }
            .sheet(isPresented: $showModels) {
                Catalog(queue: queue, model: $model)
            }
            .alert("MPScribe", isPresented: Binding(get: { queue.warning != nil }, set: { if !$0 { queue.warning = nil } })) {
                Button("OK") { queue.warning = nil }
            } message: { Text(queue.warning ?? "") }
            .onOpenURL { queue.add([$0], model: model, folder: folder) }
            .dropDestination(for: URL.self) { urls, _ in
                queue.add(urls, model: model, folder: folder)
                let links = urls.filter { $0.scheme == "https" }
                if !links.isEmpty {
                    linkInput = links.map(\.absoluteString).joined(separator: "\n")
                    showLinks = true
                }
                return !links.isEmpty || urls.contains(where: \.isFileURL)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    QueueFooter(queue: queue)
                }
            }
            .frame(minWidth: 760, minHeight: 450)
        }
        .defaultSize(width: 960, height: 610)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Добавить ссылки…", action: addLinks).keyboardShortcut("l")
                Button("Добавить файлы…", action: addFiles).keyboardShortcut("o")
            }
        }
        Settings {
            Form {
                Text(folder.isEmpty ? "Сохранять TXT рядом с записью" : folder)
                Button("Выбрать папку для всех TXT…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK, let url = panel.url { folder = url.path }
                }
                if !folder.isEmpty { Button("Сохранять рядом с записью") { folder = "" } }
            }.padding(24).frame(width: 440)
        }
    }
}

func status(_ job: Job) -> String {
    if job.running { return "Распознавание" }
    if job.failure == "Отменено" { return "Отменено" }
    if job.failure != nil { return "Ошибка" }
    return job.pending ? "В очереди" : "Готово"
}

struct Transcript: View {
    let job: Job
    @ObservedObject var queue: JobQueue
    var body: some View {
        if let url = job.output {
            Editor(job: job, url: url, queue: queue)
        } else if let problem = job.failure {
            ContentUnavailableView(problem == "Отменено" ? "Задание отменено" : "Ошибка распознавания", systemImage: "exclamationmark.triangle",
                                   description: Text(problem))
        } else if job.running {
            Text(job.model.title).font(.headline)
        } else {
            Text("В очереди")
        }
    }
}
