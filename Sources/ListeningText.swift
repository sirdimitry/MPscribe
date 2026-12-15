import SwiftUI

struct WordMark {
    let start: Int
    let end: Int
    let range: NSRange
}

extension Draft {
    func wordMarks(in text: String) -> [WordMark] {
        let source = text as NSString
        var position = 0
        var marks = [WordMark]()
        var previous: String?
        var blockLength = 0
        for cue in cues {
            let words = cue.text.split(whereSeparator: \.isWhitespace)
            guard !words.isEmpty else { continue }
            let phrase = words.joined(separator: " ")
            let name = label(cue.speaker)
            if previous != cue.speaker || blockLength >= 380 {
                let prefix = name.isEmpty ? "" : name + ": "
                position += (previous == nil ? 0 : 2) + prefix.utf16.count
                blockLength = prefix.count + phrase.count
            } else {
                position += 1
                blockLength += 1 + phrase.count
            }
            previous = cue.speaker
            let exact = cue.timings?.count == words.count && cue.original == cue.text
            for (i, word) in words.enumerated() {
                if i > 0 { position += 1 }
                let range = NSRange(location: position, length: word.utf16.count)
                guard NSMaxRange(range) <= source.length else { return marks }
                let timing = exact ? cue.timings?[i] : nil
                let span = cue.end - cue.start
                let start = timing?.start ?? cue.start + span * i / words.count
                let end = timing?.end ?? cue.start + span * (i+1) / words.count
                marks.append(WordMark(start: start, end: end, range: range))
                position = NSMaxRange(range)
            }
        }
        return marks
    }
}

struct ListeningText: NSViewRepresentable {
    let draft: Draft
    let playback: Playback
    let job: Job

    final class Coordinator: NSObject {
        var job: Job?
        var playback: Playback?

        @MainActor @objc func clicked(_ click: NSClickGestureRecognizer) {
            guard let job, let playback, let view = click.view as? NSTextView,
                  let layout = view.layoutManager, let container = view.textContainer,
                  !marks.isEmpty, view.selectedRange().length == 0 else { return }
            var point = click.location(in: view)
            point.x -= view.textContainerOrigin.x
            point.y -= view.textContainerOrigin.y
            let glyph = layout.glyphIndex(for: point, in: container)
            guard glyph < layout.numberOfGlyphs,
                  layout.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).contains(point) else { return }
            let index = layout.characterIndexForGlyph(at: glyph)
            if let mark = marks.first(where: { NSMaxRange($0.range) > index }) ?? marks.last {
                playback.seek(job, to: Double(mark.start) / 1000)
            }
        }

        var marks = [WordMark]()
        var draft: Draft?
        var active: NSRange?
        var timer: Timer?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as! NSTextView
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        scroll.drawsBackground = false
        view.textContainerInset = NSSize(width: 24, height: 24)
        let state = context.coordinator
        let click = NSClickGestureRecognizer(target: state, action: #selector(Coordinator.clicked(_:)))
        click.delaysPrimaryMouseButtonEvents = false
        view.addGestureRecognizer(click)
        state.timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak view, weak state] _ in
            MainActor.assumeIsolated {
                guard let view, let state, let manager = view.layoutManager else { return }
                let time = playback.current == state.job?.id ? playback.milliseconds : -1
                var lo = 0
                var hi = state.marks.count
                while lo < hi {
                    let mid = (lo + hi) / 2
                    if state.marks[mid].start <= time { lo = mid + 1 } else { hi = mid }
                }
                let range = lo > 0 && state.marks[lo-1].end > time ? state.marks[lo-1].range : nil
                guard range != state.active else { return }
                if let old = state.active {
                    manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: old)
                    manager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: old)
                }
                state.active = range
                if let range {
                    manager.addTemporaryAttributes([.backgroundColor: NSColor.systemBlue, .foregroundColor: NSColor.white], forCharacterRange: range)
                    view.scrollRangeToVisible(range)
                }
            }
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let state = context.coordinator
        state.job = job
        state.playback = playback
        guard state.draft != draft, let view = scroll.documentView as? NSTextView else { return }
        state.draft = draft
        state.active = nil
        let text = draft.render("txt")
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        view.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: [
            .font: NSFont.preferredFont(forTextStyle: .body), .foregroundColor: NSColor.labelColor, .paragraphStyle: style
        ]))
        state.marks = draft.wordMarks(in: text)
    }

    static func dismantleNSView(_ view: NSScrollView, coordinator: Coordinator) {
        coordinator.timer?.invalidate()
    }
}
