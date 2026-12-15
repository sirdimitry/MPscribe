import SwiftUI
import UniformTypeIdentifiers

struct Editor: View {
    let job: Job
    let url: URL
    @ObservedObject var queue: JobQueue
    @StateObject private var comparison = Comparison()
    @State private var comparing = false
    @State private var draft = Draft()
    @State private var speakerIDs: [String] = []
    @State private var legacy: String?
    @State private var error: String?
    @State private var editing = false
    @State private var loaded = false
    private var file: URL {
        JobQueue.home.appendingPathComponent("drafts/\(job.id.uuidString).json")
    }

    private func export(_ format: String) {
        let panel = NSSavePanel()
        panel.directoryURL = url.deletingLastPathComponent()
        panel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent + "." + format
        panel.allowedContentTypes = [UTType(filenameExtension: format) ?? .plainText]
        let text = draft.render(format)
        panel.begin { response in
            guard response == .OK, let target = panel.url else { return }
            do {
                try text.write(to: target, atomically: true, encoding: .utf8)
            } catch { self.error = error.localizedDescription }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let error {
                Text(error).foregroundStyle(.red).padding()
            }
            if let legacy {
                ScrollView { Text(legacy).textSelection(.enabled).padding(24) }
            } else if !loaded {
                if error == nil { ProgressView() }
            } else {
                HStack {
                    Button("Сравнить") { comparing = true }
                    Toggle("Править", isOn: $editing).toggleStyle(.button)
                    Spacer()
                    Menu("Экспорт") {
                        ForEach(["txt", "md", "srt"], id: \.self) { format in
                            Button(format.uppercased() + "…") { export(format) }
                        }
                    }.fixedSize()
                }.padding()
                Divider()
                if editing {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            Text("Правки сохраняются в приложении. Обновите файл через «Экспорт».")
                                .font(.callout).foregroundStyle(.secondary)
                            ForEach(speakerIDs, id: \.self) { key in
                                LabeledContent("Спикер " + key) {
                                    TextField("Имя во всей записи", text: Binding(
                                        get: { draft.names[key] ?? "" },
                                        set: { draft.names[key] = $0 }
                                    ))
                                }
                            }
                            Divider()
                            ForEach(draft.cues.indices, id: \.self) { index in
                                HStack(alignment: .top) {
                                    if !speakerIDs.isEmpty {
                                        Picker("Говорящий", selection: $draft.cues[index].speaker) {
                                            ForEach(speakerIDs, id: \.self) { key in
                                                Text(draft.label(key)).tag(key)
                                            }
                                        }.labelsHidden().frame(width: 142)
                                    }
                                    TextField("Реплика", text: $draft.cues[index].text, axis: .vertical)
                                        .textFieldStyle(.roundedBorder)
                                }
                            }
                        }.padding(20)
                    }
                } else {
                    ScrollView {
                        Text(draft.render("txt")).lineSpacing(6).textSelection(.enabled)
                            .frame(maxWidth: 680, alignment: .leading).padding(28)
                    }
                }
            }
        }
        .sheet(isPresented: $comparing) {
            CompareSheet(job: job, draft: $draft, queue: queue, session: comparison)
        }
        .task {
            do {
                let path = file
                if FileManager.default.fileExists(atPath: path.path) {
                    draft = try await Task.detached {
                        try JSONDecoder().decode(Draft.self, from: Data(contentsOf: path))
                    }.value
                } else {
                    legacy = try String(contentsOf: url, encoding: .utf8)
                }
                speakerIDs = draft.speakers
                loaded = true
            } catch { self.error = error.localizedDescription }
        }
        .onChange(of: draft) { _, value in
            guard loaded, legacy == nil else { return }
            do {
                try JSONEncoder().encode(value).write(to: file, options: .atomic)
                error = nil
            } catch { self.error = error.localizedDescription }
        }
        .toolbar {
            Button("Открыть TXT") { NSWorkspace.shared.open(url) }
            Button("Показать в Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
    }
}
