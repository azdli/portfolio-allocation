// Sort order for the holdings table

import Foundation

/// The holdings table's sortable columns
enum HoldingsColumn: String, CaseIterable, Identifiable {
    case holding
    case shares
    case price
    case marketValue
    case costBasis
    case gain
    case returnPercent
    case allocation
    case target
    case toTarget

    var id: Self { self }

    var title: String {
        switch self {
        case .holding: "Holding"
        case .shares: "Shares"
        case .price: "Price"
        case .marketValue: "Market Value"
        case .costBasis: "Cost Basis"
        case .gain: "Unrealized G/L"
        case .returnPercent: "Return"
        case .allocation: "Allocation"
        case .target: "Target"
        case .toTarget: "To Target"
        }
    }

    /// Names start A→Z and numbers start largest first, as in Finder
    var startsAscending: Bool { self == .holding }
}

/// Sorted column and direction, saved as e.g. "marketValue.descending"
struct HoldingsSort: Equatable, RawRepresentable {
    static let storageKey = "holdingsSort"
    static let standard = HoldingsSort.by(.marketValue)

    var column: HoldingsColumn
    var ascending: Bool

    init(column: HoldingsColumn, ascending: Bool) {
        self.column = column
        self.ascending = ascending
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: ".").map(String.init)
        guard parts.count == 2,
              let column = HoldingsColumn(rawValue: parts[0]),
              parts[1] == "ascending" || parts[1] == "descending"
        else { return nil }
        self.init(column: column, ascending: parts[1] == "ascending")
    }

    var rawValue: String {
        "\(column.rawValue).\(ascending ? "ascending" : "descending")"
    }

    /// A column's first sort
    static func by(_ column: HoldingsColumn) -> HoldingsSort {
        HoldingsSort(column: column, ascending: column.startsAscending)
    }

    /// Clicking the sorted column reverses it
    func clicking(_ column: HoldingsColumn) -> HoldingsSort {
        column == self.column ? HoldingsSort(column: column, ascending: !ascending) : .by(column)
    }
}

// MARK: - Sorting

extension HoldingsSort {
    func sorted(_ holdings: [PortfolioSnapshot.HoldingLine], cashToInvest: Double) -> [PortfolioSnapshot.HoldingLine] {
        holdings.sorted { a, b in
            if let first = order(key(a, cashToInvest: cashToInvest), key(b, cashToInvest: cashToInvest)) {
                return first
            }
            if a.value != b.value { return a.value > b.value }
            return a.asset.symbol.localizedStandardCompare(b.asset.symbol) == .orderedAscending
        }
    }

    /// Account rows sort within their holding, largest first for columns they leave blank
    func sorted(_ positions: [PortfolioSnapshot.PositionLine]) -> [PortfolioSnapshot.PositionLine] {
        positions.sorted { a, b in
            if let keyA = key(a), let keyB = key(b), let first = order(keyA, keyB) {
                return first
            }
            if a.value != b.value { return a.value > b.value }
            return a.account.displayName.localizedStandardCompare(b.account.displayName) == .orderedAscending
        }
    }

    private enum Key {
        case text(String)
        case number(Double)
        case blank
    }

    private func key(_ line: PortfolioSnapshot.HoldingLine, cashToInvest: Double) -> Key {
        switch column {
        case .holding: return .text(line.asset.symbol)
        case .shares: return .number(line.shares)
        case .price: return .number(line.asset.price)
        case .marketValue: return .number(line.value)
        case .costBasis: return .number(line.cost)
        case .gain: return .number(line.gain)
        case .returnPercent: return line.returnFraction.map(Key.number) ?? .blank
        case .allocation: return .number(line.share)
        case .target: return line.asset.targetPercent.map(Key.number) ?? .blank
        case .toTarget:
            // Same dashes as the buy column
            guard line.asset.targetPercent != nil else { return .blank }
            if cashToInvest > 0 {
                return line.suggestedBuy >= 0.5 ? .number(line.suggestedBuy) : .blank
            }
            return .number(line.gapToTarget)
        }
    }

    /// `nil` for columns account rows leave blank
    private func key(_ line: PortfolioSnapshot.PositionLine) -> Key? {
        switch column {
        case .holding: .text(line.account.displayName)
        case .shares: .number(line.position.shares)
        case .marketValue, .allocation: .number(line.value)
        case .costBasis: .number(line.cost)
        case .gain: .number(line.gain)
        case .returnPercent: line.returnFraction.map(Key.number) ?? .blank
        case .price, .target, .toTarget: nil
        }
    }

    /// `nil` on a tie. Blanks go last either way.
    private func order(_ a: Key, _ b: Key) -> Bool? {
        switch (a, b) {
        case (.blank, .blank):
            return nil
        case (.blank, _):
            return false
        case (_, .blank):
            return true
        case let (.number(x), .number(y)):
            return x == y ? nil : (x < y) == ascending
        case let (.text(x), .text(y)):
            let result = x.localizedStandardCompare(y)
            return result == .orderedSame ? nil : (result == .orderedAscending) == ascending
        default:
            return nil
        }
    }
}
