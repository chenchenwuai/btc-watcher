import Cocoa
import SwiftUI

extension AppDelegate {
    var symbolsWithCoinActions: [String] {
        guard isFuturesMode else { return [] }
        let watchlist = symbols.map { $0.1 }
        guard usesBinancePositions else { return watchlist }
        let defaults = Set(defaultSymbols.map { $0.1 })
        return watchlist.filter { !defaults.contains($0) }
    }

    @objc func showCoinActionsPanel() {
        guard !symbolsWithCoinActions.isEmpty else { return }
        let panel = coinActionsPanel ?? CoinActionsPanel(app: self)
        coinActionsPanel = panel
        panel.refresh(selectCurrentCoin: !panel.isVisible)
        panel.show(from: statusItem)
    }
}

final class CoinActionsPanel: FloatingPanel {
    private let model: CoinActionsModel

    init(app: AppDelegate) {
        model = CoinActionsModel(app: app)
        super.init(size: model.panelSize)
        let hostingView = FloatingPanelHostingView(rootView: CoinActionsView(model: model) { [weak self] in
            self?.orderOut(nil)
        })
        hostingView.sizingOptions = []
        contentView = hostingView
        model.onSelectionChange = { [weak self] in self?.resizeForSelection() }
    }

    func refresh(selectCurrentCoin: Bool = false) {
        guard !model.app.symbolsWithCoinActions.isEmpty else {
            orderOut(nil)
            return
        }
        model.refresh(selectCurrentCoin: selectCurrentCoin)
        resizeForSelection()
        title = model.app.localized("coinActions")
    }

    private func resizeForSelection() {
        let size = model.panelSize
        guard frame.size != size else { return }
        let topAlignedY = frame.maxY - size.height
        let y = max(topAlignedY, screen.map { $0.visibleFrame.minY + 8 } ?? topAlignedY)
        setFrame(NSRect(x: frame.minX, y: y, width: size.width, height: size.height), display: true)
    }
}

private final class CoinActionsModel: ObservableObject {
    unowned let app: AppDelegate
    @Published var selectedSymbol: String {
        didSet { onSelectionChange?() }
    }
    var onSelectionChange: (() -> Void)?

    var isCustomCoin: Bool {
        !app.defaultSymbols.contains(where: { $0.1 == selectedSymbol })
    }

    var panelSize: CGSize {
        let hasManualPosition = !app.usesBinancePositions && app.basePrices[selectedSymbol] != nil
        let height: CGFloat = hasManualPosition ? 313 : (app.usesBinancePositions ? 94 : 145)
        return CGSize(width: 396, height: height + (isCustomCoin ? 43 : 0))
    }

    init(app: AppDelegate) {
        self.app = app
        selectedSymbol = app.currentSymbol
    }

    func refresh(selectCurrentCoin: Bool) {
        let available = app.symbolsWithCoinActions
        if selectCurrentCoin || !available.contains(selectedSymbol) {
            selectedSymbol = available.contains(app.currentSymbol) ? app.currentSymbol : (available.first ?? app.currentSymbol)
        } else {
            objectWillChange.send()
        }
    }
}

private struct CoinActionsView: View {
    @ObservedObject var model: CoinActionsModel
    let onClose: () -> Void

    private var app: AppDelegate { model.app }
    private let muted = FloatingPanelStyle.muted
    private let rule = FloatingPanelStyle.rule
    private let danger = Color(red: 0.67, green: 0.20, blue: 0.18)

    var body: some View {
        let symbol = model.selectedSymbol
        FloatingPanelChrome(title: app.localized("coinActions"), closeTitle: app.localized("closePanel"), onClose: onClose) {
            HStack(spacing: 12) {
                Text(app.localized("tradingPair"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(muted)
                    .accessibilityHidden(true)
                Picker(app.localized("tradingPair"), selection: $model.selectedSymbol) {
                    ForEach(app.symbolsWithCoinActions, id: \.self) { symbol in
                        Text(symbol).tag(symbol)
                    }
                }
                .labelsHidden()
                .controlSize(.regular)
                Spacer(minLength: 0)
                Text(app.localized(app.isFuturesMode ? "futuresMode" : "spotMode"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.white, in: Capsule())
                    .fixedSize()
            }
            .padding(.horizontal, FloatingPanelStyle.horizontalPadding)
            .frame(height: 48)
            .background(FloatingPanelStyle.inset)
            rule.frame(height: 1).accessibilityHidden(true)

            ScrollView {
                VStack(spacing: 0) {
                    if !app.usesBinancePositions {
                        action("editPosition", icon: "square.and.pencil") { app.editPosition(for: symbol) }
                        if let entry = app.basePrices[symbol] {
                            action("clearBasePrice", icon: "eraser", destructive: true) { app.clearBasePrice(for: symbol) }
                            positionSummary(symbol: symbol, entry: entry)
                        }
                    }
                }
                .padding(.horizontal, FloatingPanelStyle.horizontalPadding)
            }
            if model.isCustomCoin {
                rule.frame(height: 1).accessibilityHidden(true)
                action("deleteWatchlistCoin", icon: "trash", destructive: true) { app.deleteCoin(symbol) }
                    .padding(.horizontal, FloatingPanelStyle.horizontalPadding)
                    .background(FloatingPanelStyle.inset)
            }
        }
    }

    private func action(_ key: String, icon: String, destructive: Bool = false, perform: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(role: destructive ? .destructive : nil, action: perform) {
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .medium))
                        .frame(width: 20)
                        .foregroundStyle(destructive ? danger : muted)
                        .accessibilityHidden(true)
                    Text(app.localized(key))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(destructive ? danger : FloatingPanelStyle.ink)
                    Spacer(minLength: 10)
                    if !destructive {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(muted)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, 4)
                .frame(minHeight: 41)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            rule.frame(height: 1).accessibilityHidden(true)
        }
    }

    private func positionSummary(symbol: String, entry: Double) -> some View {
        let mode = app.positionInputMode(for: symbol)
        let direction = app.positionDirections[symbol] == "short" ? "shortPosition" : "longPosition"
        let size = app.positionSize(for: symbol)
        return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
            GridRow {
                metric("binanceEntryPrice", value: app.formatPrice(entry))
                metric("positionDirection", value: app.localized(direction))
                metric("leverage", value: app.formatLeverage(app.positionLeverages[symbol] ?? 1))
            }
            GridRow {
                metric("inputMode", value: app.localized(mode == .quantity ? "quantityMode" : "marginMode"))
                if let size {
                    metric("margin", value: app.formatAmount(size.margin, suffix: " U"))
                    metric("quantity", value: "\(app.formatPrice(size.quantity)) \(app.coinName(for: symbol))")
                }
            }
            if let size {
                GridRow {
                    metric("notional", value: app.formatAmount(size.notional, suffix: " U"))
                }
            }
        }
        .padding(10)
        .background(FloatingPanelStyle.inset, in: RoundedRectangle(cornerRadius: 8))
        .padding(.vertical, 7)
    }

    private func metric(_ key: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(app.localized(key))
                .font(.system(size: 11))
                .foregroundStyle(muted)
            Text(value)
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
