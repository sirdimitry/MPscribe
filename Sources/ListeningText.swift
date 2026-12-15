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

final class TranscriptView: NSTextView {
    var togglePlayback: (() -> Void)?

    var seekAt: ((NSPoint) -> Void)?

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        super.mouseDown(with: event)
        if event.clickCount == 1 && selectedRange().length == 0 {
            seekAt?(point)
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49, event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
            if !event.isARepeat { togglePlayback?() }
            return
        }
        super.keyDown(with: event)
    }
}

struct ListeningText: NSViewRepresentable {
    let draft: Draft
    let playback: Playback
    let job: Job

    final class Coordinator: NSObject {
        var job: Job?
        var playback: Playback?

        @MainActor func clicked(_ location: NSPoint, in view: NSTextView) {
            guard let job, let playback,
                  let layout = view.layoutManager, let container = view.textContainer,
                  !marks.isEmpty, view.selectedRange().length == 0 else { return }
            var point = location
            point.x -= view.textContainerOrigin.x
            point.y -= view.textContainerOrigin.y
            let glyph = layout.glyphIndex(for: point, in: container)
            guard glyph < layout.numberOfGlyphs,
                  layout.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).contains(point) else { return }
            let index = layout.characterIndexForGlyph(at: glyph)
            if let mark = marks.first(where: { NSMaxRange($0.range) > index }) ?? marks.last {
                view.window?.makeFirstResponder(view)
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
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        let view = TranscriptView(frame: scroll.contentView.bounds)
        view.isVerticallyResizable = true
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.autoresizingMask = [.width]
        view.textContainer?.containerSize = NSSize(width: scroll.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        view.textContainer?.widthTracksTextView = true
        scroll.documentView = view
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        scroll.drawsBackground = false
        view.textContainerInset = NSSize(width: 24, height: 24)
        let state = context.coordinator
        view.togglePlayback = { [weak state] in
            if let job = state?.job { state?.playback?.toggle(job) }
        }
        view.seekAt = { [weak state, weak view] point in
            if let view { state?.clicked(point, in: view) }
        }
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
