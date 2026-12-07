import Cocoa
import SwiftUI

extension AppDelegate {
    @objc func showQuotePanel() {
        let panel = quotePanel ?? QuotePanel()
        quotePanel = panel
        panel.updateQuote(from: self)
        panel.show(from: statusItem)
    }

    func refreshQuotePanel() {
        guard let quotePanel, quotePanel.isVisible else { return }
        quotePanel.updateQuote(from: self)
    }
}

final class QuotePanel: FloatingPanel {
    private let hostingView = FloatingPanelHostingView(rootView: QuotePanelView())

    init() {
        super.init(size: QuotePanelView.size)
        contentView = hostingView
    }

    func updateQuote(from app: AppDelegate) {
        let price = app.latestPrices[app.currentSymbol]
        let samples = app.priceTrendHistory.samples(for: app.currentSymbol, isFutures: app.isFuturesMode)
        let status: QuotePanelView.Status
        if price == nil {
            status = .unavailable
        } else if app.watchlistRefreshFailed {
            status = .stale
        } else {
            status = .live
        }

        hostingView.rootView = QuotePanelView(
            isEnglish: app.isEnglish,
            pair: app.currentSymbol,
            icon: app.currentIcon,
            isFutures: app.isFuturesMode,
            price: price.map(app.formatPrice),
            samples: samples,
            status: status,
            onClose: { [weak self] in self?.orderOut(nil) }
        )
        title = app.localized("quotePanel")
    }
}

struct QuotePanelView: View {
    enum Status: String {
        case live = "quotePanelLive"
        case stale = "staleQuote"
        case unavailable = "quotePanelUnavailable"
    }

    static let size = CGSize(width: 336, height: 278)

    var isEnglish = true
    var pair = ""
    var icon = ""
    var isFutures = false
    var price: String?
    var samples: [PriceTrendHistory.Sample] = []
    var status: Status = .unavailable
    var onClose: () -> Void = {}

    private let muted = FloatingPanelStyle.muted
    private let rule = FloatingPanelStyle.rule
    private let accent = FloatingPanelStyle.accent
    private let blue = Color(red: 0.08, green: 0.48, blue: 0.94)
    private let mint = Color(red: 0.03, green: 0.68, blue: 0.48)

    var body: some View {
        FloatingPanelChrome(title: label("quotePanel"), closeTitle: label("closePanel"), onClose: onClose) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(icon)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .padding(.horizontal, 3)
                        .frame(width: 24, height: 24)
                        .foregroundStyle(Color(red: 0.57, green: 0.33, blue: 0.02))
                        .background(accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 7))
                        .accessibilityHidden(true)
                    Text(pair)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    Text(label(isFutures ? "futuresMode" : "spotMode"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(muted)
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(price ?? "—")
                        .font(.system(size: 35, weight: .medium, design: .monospaced))
                        .tracking(-1.5)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("USDT")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(muted)
                }
                .accessibilityElement(children: .combine)
                .padding(.top, 8)

                chart
                    .frame(height: 65)
                    .padding(.top, 9)
            }
            .padding(.horizontal, FloatingPanelStyle.horizontalPadding)
            .frame(maxHeight: .infinity)

            rule.frame(height: 1).accessibilityHidden(true)

            HStack {
                Text(label("quotePanelPeriod"))
                Spacer()
                HStack(spacing: 5) {
                    Circle()
                        .fill(status == .live ? mint : muted)
                        .frame(width: 6, height: 6)
                        .accessibilityHidden(true)
                    Text(label(status.rawValue))
                }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(muted)
            .padding(.horizontal, FloatingPanelStyle.horizontalPadding)
            .frame(height: 37)
            .background(FloatingPanelStyle.inset)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    @ViewBuilder
    private var chart: some View {
        if let first = samples.first, let last = samples.last, last.time > first.time,
           let low = samples.map(\.price).min(), let high = samples.map(\.price).max() {
            Canvas { context, size in
                let plot = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 3)
                let duration = first.time.duration(to: last.time) / .seconds(1)
                let spread = high - low
                let points = samples.map { sample in
                    let elapsed = first.time.duration(to: sample.time) / .seconds(1)
                    let fraction = spread > 0 ? (high - sample.price) / spread : 0.5
                    return CGPoint(x: plot.minX + plot.width * elapsed / duration, y: plot.minY + (plot.height - 8) * fraction)
                }
                let line = Path { path in path.addLines(points) }
                var area = line
                area.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY))
                area.addLine(to: CGPoint(x: plot.minX, y: plot.maxY))
                area.closeSubpath()
                context.fill(area, with: .linearGradient(
                    Gradient(colors: [blue.opacity(0.22), mint.opacity(0.09)]),
                    startPoint: CGPoint(x: 0, y: plot.minY),
                    endPoint: CGPoint(x: 0, y: plot.maxY)
                ))
                context.stroke(line, with: .color(blue), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(label("priceTrendDescription")))
        } else {
            RoundedRectangle(cornerRadius: 7)
                .fill(rule.opacity(0.4))
                .overlay {
                    if price != nil {
                        Text(label("quotePanelCollecting"))
                            .font(.system(size: 11))
                            .foregroundStyle(muted)
                    }
                }
        }
    }

    private func label(_ key: String) -> String {
        Constants.localized(key, isEnglish: isEnglish)
    }
}
