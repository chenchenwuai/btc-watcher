import Cocoa

extension AppDelegate {
    func setupMenu() {
        let menu = NSMenu()

        let quoteItem = NSMenuItem(title: localized("quotePanel"), action: #selector(showQuotePanel), keyEquivalent: "")
        quoteItem.target = self
        menu.addItem(quoteItem)
        menu.addItem(NSMenuItem(title: localized("addCoin"), action: #selector(addCustomCoin), keyEquivalent: "n"))
        menu.addItem(NSMenuItem.separator())

        for (name, symbol, icon) in symbols {
            let item = NSMenuItem(title: watchlistTitle(name: name, symbol: symbol), action: #selector(switchCoin(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = CoinSymbol(name: name, symbol: symbol, icon: icon)
            item.state = symbol == currentSymbol ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(NSMenuItem.separator())

        if !symbolsWithCoinActions.isEmpty {
            let coinActionsItem = NSMenuItem(title: localized("coinActions"), action: #selector(showCoinActionsPanel), keyEquivalent: "")
            coinActionsItem.target = self
            menu.addItem(coinActionsItem)
        }

        let accountItem = NSMenuItem(title: localized("binanceAccount"), action: #selector(showBinanceAccount), keyEquivalent: "")
        accountItem.target = self
        menu.addItem(accountItem)

        let contractUrl = Constants.getContractUrl(symbol: currentSymbol, isEnglish: isEnglish)
        let contractItem = NSMenuItem(title: localized("viewContract"), action: #selector(openContract), keyEquivalent: "")
        contractItem.representedObject = contractUrl
        menu.addItem(contractItem)

        menu.addItem(NSMenuItem.separator())

        let settingsItem = NSMenuItem(title: localized("settings"), action: #selector(showSettingsWindow), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let shortcuts: [(String, Selector, String)] = [
            ("1s", #selector(setInterval1s), "1"),
            ("2s", #selector(setInterval2s), "2"),
            ("5s", #selector(setInterval5s), "5"),
            (localized("autoSwitch"), #selector(toggleAutoSwitch), "a"),
            (localized("language"), #selector(toggleLanguage), "l"),
        ]
        for (title, action, key) in shortcuts {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            item.isHidden = true
            item.allowsKeyEquivalentWhenHidden = true
            menu.addItem(item)
        }

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: localized("quit"), action: #selector(quit), keyEquivalent: "q"))

        statusItem.menu = menu
        refreshQuotePanel()
        if let coinActionsPanel, coinActionsPanel.isVisible { coinActionsPanel.refresh() }
        if let binanceAccountPanel, binanceAccountPanel.isVisible { binanceAccountPanel.updateLanguage() }
        settingsWindow?.refresh()
    }

    func refreshWatchlistTitles() {
        guard let menu = statusItem.menu else { return }
        for item in menu.items {
            guard let coin = item.representedObject as? CoinSymbol else { continue }
            let title = watchlistTitle(name: coin.name, symbol: coin.symbol)
            if item.title != title {
                item.title = title
            }
        }
    }

    private func watchlistTitle(name: String, symbol: String) -> String {
        guard let price = latestPrices[symbol] else { return "\(name)   —" }
        let suffix = watchlistRefreshFailed ? " (\(localized("staleQuote")))" : ""
        return "\(name)   \(formatPrice(price))\(suffix)"
    }
}
