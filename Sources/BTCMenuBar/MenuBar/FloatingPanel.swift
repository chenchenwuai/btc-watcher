import Cocoa
import SwiftUI

class FloatingPanel: NSPanel {
    init(size: CGSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        hidesOnDeactivate = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }

    func show(from statusItem: NSStatusItem?) {
        if !isVisible, let button = statusItem?.button, let window = button.window, let screen = window.screen {
            let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
            let visible = screen.visibleFrame.insetBy(dx: 8, dy: 8)
            let x = max(visible.minX, min(anchor.midX - frame.width / 2, visible.maxX - frame.width))
            let y = max(visible.minY, min(anchor.minY - 8, visible.maxY) - frame.height)
            setFrameOrigin(NSPoint(x: x, y: y))
        } else if !isVisible {
            center()
        }
        makeKeyAndOrderFront(nil)
    }

    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }
}

final class FloatingPanelHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

enum FloatingPanelStyle {
    static let ink = Color(red: 0.21, green: 0.23, blue: 0.25)
    static let muted = Color(red: 0.36, green: 0.40, blue: 0.43)
    static let rule = Color(red: 0.91, green: 0.92, blue: 0.93)
    static let accent = Color(red: 1, green: 0.63, blue: 0.08)
    static let inset = Color(red: 0.96, green: 0.97, blue: 0.97)
    static let horizontalPadding: CGFloat = 18
}

struct FloatingPanelChrome<Content: View>: View {
    let title: String
    let closeTitle: String
    let onClose: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxHeight: .infinity)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(FloatingPanelStyle.accent).frame(height: 2).accessibilityHidden(true)
                        }
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                .overlay { FloatingPanelDragArea().accessibilityHidden(true) }
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(FloatingPanelStyle.muted)
                        .frame(width: 28, height: 28)
                        .background(FloatingPanelStyle.rule.opacity(0.6), in: Circle())
                }
                .buttonStyle(.plain)
                .help(closeTitle)
                .accessibilityLabel(Text(closeTitle))
            }
            .padding(.horizontal, FloatingPanelStyle.horizontalPadding)
            .frame(height: 43)

            FloatingPanelStyle.rule.frame(height: 1).accessibilityHidden(true)
            content
        }
        .foregroundStyle(FloatingPanelStyle.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13)
                .strokeBorder(.black.opacity(0.11), lineWidth: 1)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .environment(\.colorScheme, .light)
        .onExitCommand(perform: onClose)
    }
}

private struct FloatingPanelDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
