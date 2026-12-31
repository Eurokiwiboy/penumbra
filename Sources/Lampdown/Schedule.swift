import Foundation

/// Switches the shade on and off at fixed times of day. Pure date logic, so it can be tested without a clock.
struct Schedule: Equatable {
    var enabled = false
    var start = 21 * 60  // minutes after midnight
    var end = 7 * 60

    struct Boundary: Equatable { let date: Date; let turnsOn: Bool }

    /// Equal times would switch on and off at the same moment, so that counts as no schedule.
    var isUsable: Bool { enabled && start != end }

    /// The latest switch at or before `now`, or the first one after it.
    func boundary(_ direction: Calendar.SearchDirection, of now: Date, calendar: Calendar = .current) -> Boundary? {
        guard isUsable else { return nil }
        // Searching is exclusive, so look backwards from a moment later: a switch due exactly now counts as reached.
        let from = direction == .backward ? now.addingTimeInterval(1) : now
        let found = [(start, true), (end, false)].compactMap { minute, on in
            calendar.nextDate(after: from, matching: DateComponents(hour: minute / 60, minute: minute % 60, second: 0),
                              matchingPolicy: .nextTime, direction: direction).map { Boundary(date: $0, turnsOn: on) }
        }
        return direction == .backward ? found.max { $0.date < $1.date } : found.min { $0.date < $1.date }
    }

    static func text(_ minute: Int) -> String { String(format: "%02d:%02d", minute / 60, minute % 60) }
}
