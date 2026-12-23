import SwiftUI

extension Engine {
    var info: String {
        switch self {
        case .voices: return "Для новых заданий · 45 МБ · медленнее · возможны ошибки"
        case .e2e: return "RNN-T · Русский · 247 МБ · пунктуация и регистр"
        case .giga: return "RNN-T · Русский · 247 МБ · 6,92 с"
        case .parakeet: return "TDT 0.6B · 25 языков, включая русский · 2,51 ГБ · 10,15 с"
        case .whisper: return "large-v3-turbo · Режим русского языка · 1,61 ГБ · 15,48 с"
        }
    }
}

struct Catalog: View {
    @ObservedObject var queue: JobQueue
    @Binding var model: Engine
    @AppStorage("voicesEnabled") var voicesEnabled = false
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Локальные модели").font(.title2.bold())
            ForEach(Engine.allCases, id: \.self) { engine in
                let state = queue.states[engine] ?? .checking
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(engine.title).font(.headline)
                        Text(engine.info).foregroundStyle(.secondary)
                        Text(state.rawValue).font(.caption)
                    }
                    Spacer()
                    switch state {
                    case .ready:
                        if engine == .voices {
                            Toggle("Разделять", isOn: $voicesEnabled).toggleStyle(.switch).accessibilityLabel("Разделение спикеров")
                        } else if model == engine {
                            Label("Выбрана", systemImage: "checkmark")
                        } else {
                            Button("Выбрать") { model = engine }
                        }
                    case .checking, .downloading:
                        ProgressView().controlSize(.small)
                    case .absent, .failed:
                        Button(state == .failed ? "Повторить" : "Скачать") { queue.install(engine) }
                    }
                }
            }
            Divider()
            Text("Время для записи 8 мин 32 с на M3 Max после загрузки модели. Точность по эталону не измерялась.")
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Готово") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 580)
    }
}
