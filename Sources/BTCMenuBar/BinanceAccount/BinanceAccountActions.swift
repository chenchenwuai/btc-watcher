import Cocoa

extension AppDelegate {
    @MainActor
    func testAndSaveBinanceAccount(apiKey: String, secretKey: String) async -> String? {
        guard !isBinanceRequestInProgress else { return localized("binanceRequestInProgress") }

        let apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let secretKey = secretKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty, !secretKey.isEmpty,
              apiKey.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              secretKey.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            return localized("binanceEnterCredentials")
        }

        isBinanceRequestInProgress = true
        defer { isBinanceRequestInProgress = false }
        let credentials = BinanceCredentials(apiKey: apiKey, secretKey: Data(secretKey.utf8))
        do {
            _ = try await BinanceAccountService().openOrders(
                futures: isFuturesMode, apiKey: credentials.apiKey,
                secretKey: credentials.secretKey, configuration: configureNetwork(.ephemeral)
            )
            try await Task.detached { try credentials.save() }.value
            if usesBinancePositions { restartBinancePositionSync(using: credentials) }
            binanceAccountPanel?.credentialsDidChange()
            return nil
        } catch {
            return binanceErrorMessage(error, requestError: "binanceTestFailed")
        }
    }

    func binanceErrorMessage(_ error: Error, requestError: String = "binanceRequestError") -> String {
        switch error {
        case BinanceCredentials.Failure.missingCredentials, BinanceCredentials.Failure.invalidCredentials:
            return localized("binanceMissingCredentials")
        case BinanceCredentials.Failure.read(let status):
            return "\(localized("binanceKeychainReadError")) (\(status))"
        case BinanceCredentials.Failure.save(let status):
            return "\(localized("binanceKeychainSaveError")) (\(status))"
        case BinanceAccountService.Failure.rateLimited(let deadline):
            return String(format: localized("binanceRateLimited"), deadline.formatted(date: .abbreviated, time: .standard))
        case BinanceAccountService.Failure.rejected(let status, let code):
            let hint: String
            switch code {
            case -1021: hint = "\n" + localized("binanceClockError")
            case -2014, -2015: hint = "\n" + localized("binancePermissionError")
            default: hint = ""
            }
            let reason = code.map { "Binance \($0)" } ?? "HTTP \(status)"
            return "\(localized(requestError)) (\(reason))\(hint)"
        default:
            return localized(requestError)
        }
    }
}
