import SwiftUI

struct QueuePhase {
    let title: String
    let symbol: String
    let fraction: Double?
    let track: Bool

    @MainActor init(_ job: Job, _ queue: JobQueue) {
        let work = queue.activity
        var label = status(job)
        var icon = "clock"
        var progress: Double?
        var showTrack = job.pending && job.remote != nil
        if job.running {
            label = work.stage
            progress = work.fraction
            showTrack = progress != nil
            switch label {
            case "Загрузка модели": icon = "cpu"
            case "Сохранение TXT": label = "Экспорт TXT"; icon = "square.and.arrow.up"
            case "Разметка реплик": icon = "text.alignleft"
            case "Разделение голосов": icon = "person.2"
            case "Подготовка WAV": label = "Подготовка звука"; icon = "waveform"
            case "Подготовка", "Проверка ссылки":
                icon = "doc.text.magnifyingglass"
                label = job.remote == nil ? "Проверка файла" : "Проверка ссылки"
                showTrack = job.remote != nil
            default:
                if label.hasPrefix("Загрузка") {
                    icon = "arrow.down.circle"
                    showTrack = true
                } else { icon = "waveform" }
            }
        } else if job.pending {
            let engines = job.voices == true ? [job.model, .voices] : [job.model]
            if let missing = engines.first(where: { queue.states[$0] != .ready }) {
                icon = "cpu"
                switch queue.states[missing] {
                case .absent: label = "Нужна модель"
                case .downloading: label = "Загрузка модели"
                case .failed: label = "Ошибка модели"
                default: label = "Проверка модели"
                }
            }
        } else if job.output != nil { icon = "checkmark.circle.fill" }
        else { icon = job.failure == "Отменено" ? "minus.circle" : "exclamationmark.triangle.fill" }
        title = label
        symbol = icon
        fraction = progress
        track = showTrack
    }
}

struct QueueRow: View {
    let job: Job
    @ObservedObject var queue: JobQueue
    @EnvironmentObject var playback: Playback
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let phase = QueuePhase(job, queue)
        let selected = queue.selection.contains(job.id)
        let ink: Color = selected ? .primary : job.running ? .accentColor :
            job.output != nil ? .teal : phase.symbol.contains("triangle") ? .orange : .secondary
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: phase.symbol).font(.body.weight(.medium))
                .foregroundStyle(ink).frame(width: 17, height: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(job.source.lastPathComponent).font(.body.weight(.medium))
                        .lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    PlayControl(job: job, queue: queue)
                }
                HStack(spacing: 5) {
                    Text(phase.title).layoutPriority(1)
                    Text("·").accessibilityHidden(true)
                    Text(job.model.title).truncationMode(.tail)
                    if let value = phase.fraction {
                        Spacer(minLength: 0)
                        Text(value, format: .percent.precision(.fractionLength(0)))
                            .monospacedDigit().layoutPriority(2)
                    }
                }
                .font(.subheadline).lineLimit(1)
                .foregroundStyle(selected || contrast == .increased ? Color.primary : Color.primary.opacity(0.76))
                if phase.track {
                    ProgressView(value: phase.fraction ?? 0)
                        .tint(selected ? Color.primary : .accentColor).controlSize(.small)
                        .animation(reduce ? nil : .linear(duration: 0.16), value: phase.fraction)
                        .id(job.running)
                        .accessibilityLabel(phase.title)
                        .accessibilityValue(phase.fraction.map { $0.formatted(.percent) } ?? "Размер пока неизвестен")
                }
                if playback.current == job.id {
                    TimelineView(.periodic(from: .now, by: playback.playing ? 0.15 : 0.4)) { _ in
                        let seconds = Double(playback.milliseconds) / 1000
                        ProgressView(value: playback.duration > 0 ? min(1, seconds / playback.duration) : 0)
                            .controlSize(.small).tint(selected ? Color.primary : .blue)
                            .accessibilityLabel("Позиция воспроизведения")
                            .accessibilityValue(WorkStatus.clock(seconds) + " из " + WorkStatus.clock(playback.duration))
                    }
                }
            }
        }
        .padding(.vertical, 7).contentShape(Rectangle())
    }
}

struct QueueDetail: View {
    let job: Job
    @ObservedObject var queue: JobQueue
    var body: some View {
        let phase = QueuePhase(job, queue)
        VStack(spacing: 12) {
            Image(systemName: phase.symbol).font(.system(size: 30, weight: .medium))
                .foregroundStyle(Color.accentColor).accessibilityHidden(true)
            Text(job.source.lastPathComponent).font(.title3.weight(.semibold))
                .lineLimit(2).truncationMode(.middle).multilineTextAlignment(.center)
            Text(job.model.title).foregroundStyle(.secondary)
            Divider().padding(.vertical, 4)
            HStack {
                Text(phase.title)
                Spacer()
                if let value = phase.fraction {
                    Text(value, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                }
            }.font(.headline)
            if let value = phase.fraction {
                ProgressView(value: value).accessibilityLabel(phase.title)
                if let duration = queue.activity.duration {
                    HStack {
                        Text("Обработано " + WorkStatus.clock(duration * value))
                        Spacer()
                        Text("Осталось " + WorkStatus.clock(duration * (1-value)))
                    }.font(.callout).monospacedDigit().foregroundStyle(.secondary)
                }
            }
        }.frame(maxWidth: 380).padding(20)
    }
}

struct DropHighlight: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.accentColor.opacity(0.09))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.accentColor, lineWidth: 3))
            .padding(6).opacity(active ? 1 : 0)
            .animation(reduce || active ? nil : .easeOut(duration: 0.14), value: active)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
