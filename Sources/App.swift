import SwiftUI

@main struct MPScribe: App {
    @StateObject private var queue = JobQueue()
    @AppStorage("engine") var model = Engine.giga
    @AppStorage("outputDirectory") var folder = ""

    @State private var showModels = false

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
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: job.pending ? "clock" : job.output == nil ? "exclamationmark.triangle" : "checkmark.circle")
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(job.source.lastPathComponent).lineLimit(1).truncationMode(.middle)
                            Text(job.model.title + " · " + status(job)).font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 5)
                }
                .onDeleteCommand { queue.remove() }
                .navigationTitle("Очередь")
                .navigationSplitViewColumnWidth(min: 220, ideal: 265)
            } detail: {
                Group {
                    if let job = queue.jobs.first(where: { queue.selection.contains($0.id) }) {
                        VStack {
                            Transcript(job: job).id(job.id)
                            if job.failure != nil {
                                Button("Повторить") { queue.retry(job) }
                            } else if job.output == nil {
                                if job.pending, queue.states[job.model] != .ready {
                                    Button("Модели · " + (queue.states[job.model]?.rawValue ?? "Проверка")) { showModels = true }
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
                        ForEach(Engine.allCases, id: \.self) { Text($0.title).tag($0) }
                    }.labelsHidden().pickerStyle(.menu)
                    Button(action: addFiles) { Label("Добавить файлы", systemImage: "plus") }
                }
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
                return urls.contains(where: \.isFileURL)
            }
            .frame(minWidth: 760, minHeight: 450)
        }
        .defaultSize(width: 960, height: 610)
        .commands {
            CommandGroup(replacing: .newItem) {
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
    @State private var content = ""
    var body: some View {
        if let url = job.output {
            ScrollView {
                Text(content).font(.body).lineSpacing(6).textSelection(.enabled)
                    .frame(maxWidth: 680, alignment: .leading).padding(32)
            }
            .task(id: url) {
                content = await Task.detached {
                    do { return try String(contentsOf: url, encoding: .utf8) }
                    catch { return error.localizedDescription }
                }.value
            }
            .toolbar {
                Button("Открыть TXT") { NSWorkspace.shared.open(url) }
                Button("Показать в Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
        } else if let problem = job.failure {
            ContentUnavailableView(problem == "Отменено" ? "Задание отменено" : "Ошибка распознавания", systemImage: "exclamationmark.triangle",
                                   description: Text(problem))
        } else if job.running {
            ProgressView("Распознавание · " + job.model.title)
        } else {
            Text("В очереди")
        }
    }
}
