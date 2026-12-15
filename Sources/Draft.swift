import Foundation

struct WordTiming: Codable, Equatable {
    let start: Int
    let end: Int
}

struct Cue: Codable, Equatable {
    var start: Int
    var end: Int
    var text: String
    var speaker: String
    var timings: [WordTiming]?
    var original: String?
}

struct Draft: Codable, Equatable {
    var cues: [Cue] = []
    var names: [String: String] = [:]

    var speakers: [String] {
        Set(cues.map(\.speaker)).subtracting([""]).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func label(_ speaker: String) -> String {
        guard !speaker.isEmpty else { return "" }
        let name = names[speaker, default: ""].trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Спикер " + speaker : name
    }

    static func stamp(_ value: Int) -> String {
        String(format: "%02d:%02d:%02d,%03d", value / 3600000, value / 60000 % 60, value / 1000 % 60, value % 1000)
    }

    func render(_ format: String) -> String {
        var blocks = [String]()
        var previous: String?
        for cue in cues {
            let text = cue.text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !text.isEmpty else { continue }
            let name = label(cue.speaker)
            let prefix = name.isEmpty ? "" : (format == "md" ? "**\(name)**: " : "\(name): ")
            if format == "srt" {
                let range = Self.stamp(cue.start) + " --> " + Self.stamp(cue.end)
                blocks.append("\(blocks.count + 1)\n\(range)\n\(prefix)\(text)")
            } else if previous != cue.speaker || (blocks.last?.count ?? 0) >= 380 {
                blocks.append(prefix + text)
            } else {
                blocks[blocks.count - 1] += " " + text
            }
            previous = cue.speaker
        }
        return blocks.joined(separator: "\n\n") + "\n"
    }
}
