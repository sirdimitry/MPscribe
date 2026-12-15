import SwiftUI

struct LinkChoice: Codable {
    let link: String
    let name: String
    let title: String
    let size: Int64?
}

struct LinkPreview: Decodable, Identifiable {
    struct Variant: Decodable {
        let title: String
        let size: Int64?
        var display: String {
            let bytes = size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
            return title + " · " + (bytes ?? "размер неизвестен")
        }
    }
    let link: String
    let name: String
    let variants: [Variant]
    let issue: String?
    let directory: Bool?
    let listed: Bool?
    var selected = 0
    var include = true
    var id: String { link }
    enum CodingKeys: String, CodingKey { case link, name, variants, issue, directory, listed }

    static func inspect(_ links: [String], home: URL) throws -> [LinkPreview] {
        let process = Process()
        process.executableURL = home.appendingPathComponent("runtime/bin/python")
        process.arguments = ["-B", Bundle.main.resourceURL!.appendingPathComponent("links.py").path]
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let data = try JSONEncoder().encode(links)
        try process.run()
        try input.fileHandleForWriting.write(contentsOf: data)
        try input.fileHandleForWriting.close()
        let result = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        var rows = try JSONDecoder().decode([LinkPreview].self, from: result)
        for i in rows.indices where rows[i].listed == true || rows[i].issue != nil {
            rows[i].include = false
        }
        return rows
    }
}

struct LinkSheet: View {
    @ObservedObject var queue: JobQueue
    let model: Engine
    let folder: String
    @Binding var input: String
    let inspectPaste: Bool
    @Environment(\.dismiss) var dismiss
    @State private var rows = [LinkPreview]()
    @State private var busy = false
    @State private var issue: String?

    private var choices: [LinkChoice] {
        rows.compactMap { row in
            guard row.include, row.variants.indices.contains(row.selected) else { return nil }
            let option = row.variants[row.selected]
            return LinkChoice(link: row.link, name: row.name, title: option.title, size: option.size)
        }
    }

    @State private var previous: [LinkPreview]?

    private var isListing: Bool { rows.contains { $0.listed == true } }

    private var summary: String {
        let items = choices
        let known = items.compactMap(\.size)
        let bytes = ByteCountFormatter.string(fromByteCount: known.reduce(0,+), countStyle: .file)
        let unknown = items.count - known.count
        return "Выбрано · \(items.count)   " + (known.isEmpty ? "" : bytes) +
            (unknown > 0 ? "   Без размера · \(unknown)" : "")
    }

    private func selectAll(_ include: Bool) {
        for index in rows.indices where !rows[index].variants.isEmpty {
            rows[index].include = include
        }
    }

    private func inspect(_ subset: [String]? = nil, expanding: String? = nil) {
        var seen = Set<String>()
        let links = subset ?? input.split(whereSeparator: \.isWhitespace).map(String.init).filter { seen.insert($0).inserted }
        guard !links.isEmpty else { return }
        busy = true
        issue = nil
        let home = JobQueue.home
        Task {
            defer { busy = false }
            do {
                let found = try await Task.detached { try LinkPreview.inspect(links, home: home) }.value
                if let expanding, let index = rows.firstIndex(where: { $0.link == expanding }) {
                    if found.count == 1, let message = found.first?.issue {
                        issue = message
                        return
                    }
                    rows.remove(at: index)
                    let existing = Set(rows.map(\.link))
                    rows.insert(contentsOf: found.filter { !existing.contains($0.link) }, at: index)
                } else {
                    if subset != nil { previous = rows }
                    rows = found
                }
            } catch { issue = "Проверка ссылок не удалась. Проверьте установку движка." }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Добавить по ссылке").font(.title2.bold())
            if rows.isEmpty {
                Text("Публичные файлы и папки Яндекс Диска, Google Drive, Облака Mail и Nextcloud. По одной ссылке на строку.")
                TextEditor(text: $input).font(.body).frame(height: 130)
                    .accessibilityLabel("Ссылки на записи").disabled(busy)
                if busy { ProgressView("Проверка ссылок").progressViewStyle(.linear) }
            } else {
                if isListing {
                    HStack {
                        Button("Выбрать все") { selectAll(true) }
                        Button("Снять выбор") { selectAll(false) }
                    }.disabled(busy)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach($rows) { $row in
                            if row.directory == true {
                                Button { inspect([row.link], expanding: row.link) } label: {
                                    Label(row.name, systemImage: "folder")
                                }
                            } else if let message = row.issue {
                                Label("Строка " + String((rows.firstIndex(where: { $0.id == row.id }) ?? 0)+1) + " · " + message, systemImage: "exclamationmark.triangle")
                            } else if isListing {
                                HStack {
                                    Toggle(row.name, isOn: $row.include).toggleStyle(.checkbox)
                                    Spacer()
                                    if let size = row.variants.first?.size {
                                        Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            } else {
                                Toggle(row.name, isOn: $row.include).toggleStyle(.checkbox)
                                Picker("Скачать", selection: $row.selected) {
                                    ForEach(row.variants.indices, id: \.self) { i in
                                        Text(row.variants[i].display).tag(i)
                                    }
                                }.disabled(!row.include)
                            }
                            Divider()
                        }
                    }
                }.frame(height: 285).disabled(busy)
                Text(summary).font(.headline)
                if busy { ProgressView("Проверка выбранных файлов").progressViewStyle(.linear) }
                if !isListing && choices.contains(where: { $0.size == nil }) {
                    Text("Для части файлов размер неизвестен. Подтвердите загрузку выбранных вариантов.").foregroundStyle(.secondary)
                }
                HStack {
                    if let previous {
                        Button("К выбору файлов") { rows = previous; self.previous = nil }
                    }
                    Button("Изменить ссылки") { rows = []; previous = nil; issue = nil }
                }.disabled(busy)
            }
            if let issue { Text(issue).foregroundStyle(.red) }
            Text("TXT · " + (folder.isEmpty ? "Документы/MPScribe" : folder)).font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Отмена") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if rows.isEmpty {
                    Button("Проверить") { inspect() }.disabled(busy || input.isEmpty).keyboardShortcut(.defaultAction)
                } else if isListing {
                    Button("Проверить выбранные") { inspect(choices.map(\.link)) }
                        .disabled(choices.isEmpty || busy).buttonStyle(.borderedProminent)
                } else {
                    Button("Скачать и распознать (\(choices.count))") {
                        queue.addLinks(choices, model: model, folder: folder)
                        input = ""
                        dismiss()
                    }.disabled(choices.isEmpty).buttonStyle(.borderedProminent)
                }
            }
        }.padding(24).frame(width: 560)
        .onAppear { if inspectPaste && rows.isEmpty && !busy { inspect() } }
    }
}
