import SwiftUI
import AVFoundation

@MainActor final class Playback: ObservableObject {
    @Published private(set) var current: UUID?
    @Published private(set) var playing = false
    @Published private(set) var failed: UUID?
    private var audio: AVAudioPlayer?
    private var token = UUID()
    private var temporary: URL?
    private var decoder: Process?

    var milliseconds: Int { Int((audio?.currentTime ?? pendingTime) * 1000) }

    private var pendingTime: Double = 0
    var duration: Double { audio?.duration ?? 0 }

    func seek(_ job: Job, to seconds: Double) {
        if current != job.id { prepare(job, autoplay: false) }
        guard current == job.id else { return }
        pause()
        pendingTime = max(0, seconds)
        if let audio {
            audio.currentTime = min(pendingTime, max(0, duration - 0.05))
        }
    }

    func stop() {
        pendingTime = 0
        token = UUID()
        if let decoder, decoder.isRunning { decoder.terminate() }
        decoder = nil
        audio?.stop()
        audio = nil
        if let temporary { try? FileManager.default.removeItem(at: temporary) }
        temporary = nil
        current = nil
        playing = false
    }

    func pause() {
        audio?.pause()
        playing = false
    }

    func toggle(_ job: Job) {
        if current == job.id {
            if let audio {
                if playing { pause() } else { playing = audio.play() }
            } else { playing.toggle() }
            return
        }
        prepare(job, autoplay: true)
    }

    private func prepare(_ job: Job, autoplay: Bool) {
        stop()
        guard job.available else { return }
        let id = token
        current = job.id
        failed = nil
        playing = autoplay
        let wav = FileManager.default.temporaryDirectory.appendingPathComponent(id.uuidString + ".wav")
        let process = Process()
        process.executableURL = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("ffmpeg")
        process.arguments = ["-nostdin", "-v", "error", "-i", job.source.path, "-map", "0:a:0",
                             "-ac", "1", "-ar", "24000", "-c:a", "pcm_s16le", wav.path]
        decoder = process
        do { try process.run() }
        catch { failed = job.id; stop(); return }
        Task {
            let code = await Task.detached {
                process.waitUntilExit()
                return process.terminationStatus
            }.value
            guard token == id else {
                try? FileManager.default.removeItem(at: wav)
                return
            }
            decoder = nil
            temporary = wav
            guard code == 0, let player = try? AVAudioPlayer(contentsOf: wav), player.prepareToPlay() else {
                failed = job.id
                stop()
                return
            }
            audio = player
            player.currentTime = min(pendingTime, max(0, duration - 0.05))
            if playing { playing = player.play() }
            while token == id {
                try? await Task.sleep(for: .milliseconds(120))
                if token == id && playing && !player.isPlaying { stop() }
            }
        }
    }
}

extension Job {
    var available: Bool {
        guard source.isFileURL, FileManager.default.isReadableFile(atPath: source.path),
              let size = try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize else { return false }
        return size > 0
    }
}

struct PlayControl: View {
    let job: Job
    @ObservedObject var queue: JobQueue
    @EnvironmentObject var playback: Playback
    @State private var available = false

    var body: some View {
        ZStack {
            if available && playback.failed != job.id {
                let active = playback.current == job.id && playback.playing
                Button {
                    queue.selection = [job.id]
                    playback.toggle(job)
                } label: {
                    Image(systemName: active ? "pause.circle" : "play.circle").font(.body)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(active ? "Пауза" : "Воспроизвести")
            }
        }
        .task(id: job.running) {
            while !Task.isCancelled {
                let readable = await Task.detached(priority: .utility) { job.available }.value
                guard !Task.isCancelled else { return }
                available = readable
                do { try await Task.sleep(for: .seconds(job.running ? 0.5 : 3)) }
                catch { break }
            }
        }
    }
}
