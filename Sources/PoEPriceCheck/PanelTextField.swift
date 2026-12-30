import AppKit
import SwiftUI

final class ActivatingTextField: NSTextField {
    var onMouseDown: () -> Void = {}

    override func mouseDown(with event: NSEvent) {
        onMouseDown()
        super.mouseDown(with: event)
    }
}

struct PanelTextField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var fontSize: CGFloat
    var onActivate: () -> Void

    func makeNSView(context: Context) -> ActivatingTextField {
        let field = ActivatingTextField()
        field.isEditable = true
        field.isSelectable = true
        field.isBezeled = true
        field.drawsBackground = true
        field.backgroundColor = NSColor(white: 0.16, alpha: 1)
        field.textColor = .white
        field.alignment = .center
        field.placeholderString = placeholder
        field.font = NSFont.systemFont(ofSize: fontSize)
        field.cell?.isScrollable = true
        field.cell?.lineBreakMode = .byTruncatingTail
        field.delegate = context.coordinator
        field.onMouseDown = onActivate
        return field
    }

    func updateNSView(_ field: ActivatingTextField, context: Context) {
        if field.stringValue != text { field.stringValue = text }
        field.placeholderString = placeholder
        field.font = NSFont.systemFont(ofSize: fontSize)
        field.onMouseDown = onActivate
        context.coordinator.textBinding = _text
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var textBinding: Binding<String>?

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            textBinding?.wrappedValue = field.stringValue
        }
    }
}
