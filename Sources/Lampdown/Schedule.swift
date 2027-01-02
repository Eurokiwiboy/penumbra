import Foundation

/// Switches the shade at fixed times of day: on, later to Red if wanted, and off. Pure date logic, so it can be tested without a clock.
struct Schedule: Equatable {
    var enabled = false
    var start = 21 * 60  // minutes after midnight
    var end = 7 * 60
    var lateOn = false
    var late = 23 * 60  // when the shade turns Red

    enum Switch: Equatable { case on, red, off }
    struct Boundary: Equatable { let date: Date; let to: Switch }

    /// Equal times would switch on and off at the same moment, so that counts as no schedule.
    var isUsable: Bool { enabled && start != end }
    /// The Red time has to fall between the other two, also across midnight.
    var lateFits: Bool { (late - start + 1440) % 1440 < (end - start + 1440) % 1440 && late != start }
    var usesRed: Bool { isUsable && lateOn && lateFits }

    /// The latest switch at or before `now`, or the first one after it. `only` looks for one kind of switch.
    func boundary(_ direction: Calendar.SearchDirection, of now: Date, only: Switch? = nil, calendar: Calendar = .current) -> Boundary? {
        guard isUsable else { return nil }
        // Searching is exclusive, so look backwards from a moment later: a switch due exactly now counts as reached.
        let from = direction == .backward ? now.addingTimeInterval(1) : now
        let times: [(Int, Switch)] = [(start, .on), (end, .off)] + (usesRed ? [(late, .red)] : [])
        let found = times.filter { only == nil || $0.1 == only }.compactMap { minute, to in
            calendar.nextDate(after: from, matching: DateComponents(hour: minute / 60, minute: minute % 60, second: 0),
                              matchingPolicy: .nextTime, direction: direction).map { Boundary(date: $0, to: to) }
        }
        return direction == .backward ? found.max { $0.date < $1.date } : found.min { $0.date < $1.date }
    }

    static func text(_ minute: Int) -> String { String(format: "%02d:%02d", minute / 60, minute % 60) }
}
