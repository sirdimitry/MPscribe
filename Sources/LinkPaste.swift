import SwiftUI

struct LinkPaste: NSViewRepresentable {
    let files: ([URL]) -> Void
    let receive: (String) -> Void

    static func links(_ text: String) -> String? {
        let items = text.split(whereSeparator: \.isWhitespace)
        guard !items.isEmpty, items.allSatisfy({ item in
            guard let url = URL(string: String(item)) else { return false }
            return url.scheme?.lowercased() == "https" && url.host != nil
        }) else { return nil }
        return items.joined(separator: "\n")
    }

    final class Host: NSView {
        var monitor: Any?
        var files: (([URL]) -> Void)?
        var receive: ((String) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, window.isKeyWindow,
                      event.window === window, window.attachedSheet == nil,
                      event.modifierFlags.intersection([.command, .option, .shift, .control]) == .command,
                      event.charactersIgnoringModifiers?.lowercased() == "v" || event.keyCode == 9,
                      (window.firstResponder as? NSTextView)?.isEditable != true else { return event }
                let board = NSPasteboard.general
                if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
                   !urls.isEmpty {
                    self.files?(urls)
                    return nil
                }
                guard let text = board.string(forType: .string) ?? board.string(forType: .URL),
                      let links = LinkPaste.links(text) else { return event }
                self.receive?(links)
                return nil
            }
        }
    }

    func makeNSView(context: Context) -> Host { Host() }
    func updateNSView(_ view: Host, context: Context) { view.files = files; view.receive = receive }
}
