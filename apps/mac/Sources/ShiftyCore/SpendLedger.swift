/// Estimated spend for one calendar month. Resets itself when the month changes.
public struct SpendLedger: Codable, Equatable, Sendable {
    public private(set) var month: String
    public private(set) var spent: Double

    public init(month: String, spent: Double = 0) {
        self.month = month
        self.spent = spent
    }

    public func total(in currentMonth: String) -> Double { month == currentMonth ? spent : 0 }

    public mutating func add(_ cost: Double, in currentMonth: String) {
        spent = total(in: currentMonth) + max(0, cost)
        month = currentMonth
    }

    public func allowsRequest(limit: Double, in currentMonth: String) -> Bool { total(in: currentMonth) < limit }
}
