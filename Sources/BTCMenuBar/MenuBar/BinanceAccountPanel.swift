import Cocoa
import SwiftUI

extension AppDelegate {
    @objc func showBinanceAccount() {
        let panel = binanceAccountPanel ?? BinanceAccountPanel(app: self)
        binanceAccountPanel = panel
        panel.updateLanguage()
        if !panel.isVisible { panel.reload() }
        panel.show(from: statusItem)
    }
}

final class BinanceAccountPanel: FloatingPanel {
    private let model: BinanceAccountPanelModel
    private var request: Task<Void, Never>?

    init(app: AppDelegate) {
        model = BinanceAccountPanelModel(app: app)
        super.init(size: BinanceAccountView.size)
        contentView = FloatingPanelHostingView(rootView: BinanceAccountView(
            model: model,
            onRefresh: { [weak self] in self?.reload() },
            onClose: { [weak self] in self?.orderOut(nil) }
        ))
    }

    func updateLanguage() {
        title = model.app.localized("binanceAccount")
        model.objectWillChange.send()
    }

    func reload() {
        guard request == nil else { return }
        let configuration = model.app.configureNetwork(.ephemeral)
        model.state = .loading
        request = Task { @MainActor [weak self] in
            let state: BinanceAccountPanelModel.State
            do {
                let credentials = try await Task.detached { try BinanceCredentials.load() }.value
                try Task.checkCancellation()
                let snapshot = await BinanceAccountService().accountSnapshot(
                    apiKey: credentials.apiKey, secretKey: credentials.secretKey, configuration: configuration
                )
                state = .loaded(snapshot)
            } catch {
                state = .failed(error)
            }
            guard !Task.isCancelled else { return }
            self?.request = nil
            self?.model.state = state
        }
    }

    func credentialsDidChange() {
        guard isVisible else { return }
        request?.cancel()
        request = nil
        reload()
    }

    override func orderOut(_ sender: Any?) {
        request?.cancel()
        request = nil
        model.state = .loading
        super.orderOut(sender)
    }
}

private final class BinanceAccountPanelModel: ObservableObject {
    enum State {
        case loading
        case loaded(BinanceAccountSnapshot)
        case failed(Error)
    }

    unowned let app: AppDelegate
    @Published var state: State = .loading

    init(app: AppDelegate) {
        self.app = app
    }
}

private struct BinanceAccountView: View {
    private enum Tab: Hashable {
        case positions, orders
    }

    static let size = CGSize(width: 464, height: 420)

    @ObservedObject var model: BinanceAccountPanelModel
    let onRefresh: () -> Void
    let onClose: () -> Void
    @State private var tab: Tab = .positions

    private var app: AppDelegate { model.app }
    private var isLoading: Bool {
        if case .loading = model.state { return true }
        return false
    }

    private let muted = FloatingPanelStyle.muted
    private let rule = FloatingPanelStyle.rule
    private let gain = Color(red: 0.06, green: 0.46, blue: 0.34)
    private let loss = Color(red: 0.67, green: 0.20, blue: 0.18)

    var body: some View {
        FloatingPanelChrome(title: label("binanceAccount"), closeTitle: label("closePanel"), onClose: onClose) {
            HStack(spacing: 12) {
                Picker(label("binanceAccount"), selection: $tab) {
                    Text(label("binancePositions")).tag(Tab.positions)
                    Text(label("binanceOpenOrders")).tag(Tab.orders)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 240)
                Spacer(minLength: 0)
                Button(action: onRefresh) {
                    Label(label("binanceRefreshAccount"), systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
                .disabled(isLoading)
            }
            .padding(.horizontal, FloatingPanelStyle.horizontalPadding)
            .frame(height: 43)
            .background(FloatingPanelStyle.inset)
            rule.frame(height: 1).accessibilityHidden(true)

            switch model.state {
            case .loading:
                VStack(spacing: 10) {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                    Text(label("binanceLoadingAccount")).foregroundStyle(muted)
                }
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let error):
                message(app.binanceErrorMessage(error, requestError: "binanceAccountError"), warning: true)
            case .loaded(let snapshot):
                switch tab {
                case .positions: positions(snapshot.positions)
                case .orders: orders(snapshot)
                }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    @ViewBuilder
    private func positions(_ result: Result<[BinanceFuturesPosition], Error>) -> some View {
        switch result {
        case .success(let positions) where positions.isEmpty:
            message(label("binanceEmptyPositions"))
        case .success(let positions):
            let sorted = positions.sorted { ($0.symbol, $0.positionSide) < ($1.symbol, $1.positionSide) }
            ScrollView {
                LazyVStack(spacing: 0) {
                    sectionHeading("binanceFuturesPositions", count: sorted.count)
                    ForEach(Array(sorted.enumerated()), id: \.offset) { _, position in
                        positionRow(position)
                        rule.frame(height: 1).accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, FloatingPanelStyle.horizontalPadding)
            }
        case .failure(let error):
            message(app.binanceErrorMessage(error, requestError: "binancePositionsError"), warning: true)
        }
    }

    @ViewBuilder
    private func orders(_ snapshot: BinanceAccountSnapshot) -> some View {
        let groups = [
            ("binanceSpotOrders", snapshot.spotOrders),
            ("binanceFuturesOrders", snapshot.futuresOrders),
            ("binanceConditionalOrders", snapshot.conditionalOrders)
        ]
        if groups.allSatisfy({ (try? $0.1.get().isEmpty) == true }) {
            message(label("binanceEmptyOrders"))
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(groups, id: \.0) { key, result in
                        LazyVStack(spacing: 0) {
                            switch result {
                            case .success(let orders) where !orders.isEmpty:
                                sectionHeading(key, count: orders.count)
                                ForEach(Array(orders.sorted { $0.symbol < $1.symbol }.enumerated()), id: \.offset) { _, order in
                                    orderRow(order)
                                    rule.frame(height: 1).accessibilityHidden(true)
                                }
                            case .failure(let error):
                                sectionHeading(key)
                                Text(app.binanceErrorMessage(error))
                                    .font(.system(size: 12))
                                    .foregroundStyle(loss)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 10)
                            default:
                                EmptyView()
                            }
                        }
                    }
                }
                .padding(.horizontal, FloatingPanelStyle.horizontalPadding)
            }
        }
    }

    private func sectionHeading(_ key: String, count: Int? = nil) -> some View {
        HStack {
            Text(label(key)).accessibilityAddTraits(.isHeader)
            Spacer()
            if let count {
                Text(count.formatted()).monospacedDigit()
            }
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(muted)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { rule.frame(height: 1).accessibilityHidden(true) }
    }

    private func message(_ text: String, warning: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(warning ? loss : muted)
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func positionRow(_ position: BinanceFuturesPosition) -> some View {
        let directionColor = position.isShort ? loss : gain
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text(position.symbol)
                    .font(.system(size: 14, weight: .semibold))
                badge(label(position.isShort ? "shortPosition" : "longPosition"), color: directionColor)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(app.formatSignedAmount(position.unrealizedPnl, suffix: " \(position.marginAsset)"))
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                        .foregroundStyle(position.unrealizedPnl < 0 ? loss : gain)
                    Text(label("showPnl")).font(.system(size: 10)).foregroundStyle(muted)
                }
                .multilineTextAlignment(.trailing)
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 16) {
                metric("binanceEntryPrice", value: app.formatPrice(position.entryPrice))
                metric("binanceMarkPrice", value: app.formatPrice(position.markPrice))
                metric("quantity", value: position.quantity)
            }
        }
        .padding(.vertical, 12)
    }

    private func orderRow(_ order: BinanceOpenOrder) -> some View {
        let orderType = order.orderType ?? order.type
        let status = order.algoStatus ?? order.status
        let position = order.positionSide.flatMap { $0 == "BOTH" ? nil : $0 }
        let details = [orderType, position, status].compactMap { $0 }.joined(separator: " · ")

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text(order.symbol).font(.system(size: 14, weight: .semibold))
                if order.side == "BUY" || order.side == "SELL" {
                    let buy = order.side == "BUY"
                    badge(label(buy ? "binanceBuyOrder" : "binanceSellOrder"), color: buy ? gain : loss)
                } else {
                    badge(order.side, color: muted)
                }
                Spacer(minLength: 8)
                Text(details)
                    .font(.system(size: 11))
                    .foregroundStyle(muted)
                    .multilineTextAlignment(.trailing)
            }
            Grid(horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow {
                    if let price = positive(order.price) {
                        metric("binanceOrderPrice", value: price)
                    }
                    if let trigger = positive(order.triggerPrice ?? order.stopPrice) {
                        metric("binanceTriggerPrice", value: trigger)
                    }
                    if order.closePosition == true {
                        Text(label("binanceClosePosition"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(muted)
                    } else if let quantity = order.quantity ?? order.origQty {
                        metric("quantity", value: quantity)
                    }
                    if let filled = positive(order.executedQty) {
                        metric("binanceExecutedQuantity", value: filled)
                    }
                }
            }
        }
        .padding(.vertical, 12)
    }

    private func positive(_ value: String?) -> String? {
        guard let value, let number = Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")),
              number > 0 else { return nil }
        return value
    }

    private func badge(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.10), in: Capsule())
            .fixedSize()
    }

    private func metric(_ key: String, value: String) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text(label(key)).font(.system(size: 11)).foregroundStyle(muted)
            Text(value).font(.system(size: 12, weight: .medium).monospacedDigit())
        }
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }

    private func label(_ key: String) -> String {
        app.localized(key)
    }
}
