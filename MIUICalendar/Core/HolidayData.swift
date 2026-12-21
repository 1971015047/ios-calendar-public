import Foundation

enum HolidayBadge: String, Codable, Hashable {
    case rest = "休"
    case work = "班"
}

struct HolidayEntry: Codable, Hashable {
    let date: String
    let name: String
    let type: String
}

struct HolidayFile: Codable {
    let version: Int
    let updated: String
    let source: String?
    let note: String?
    let days: [HolidayEntry]
}

/// Official statutory holiday days. Weekends are not marked with a badge, matching MIUI Calendar.
final class HolidayCalendar {
    private(set) var badges: [Int: HolidayBadge] = [:]
    private(set) var names: [Int: String] = [:]
    private(set) var source: String?
    private(set) var note: String?
    private(set) var updated: String?

    static let shared = HolidayCalendar(bundle: .main)

    convenience init(bundle: Bundle) {
        if let url = bundle.url(forResource: "holidays", withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            self.init(data: data)
        } else {
            self.init(data: nil)
        }
    }

    init(data: Data?) {
        guard let data,
              let file = try? JSONDecoder().decode(HolidayFile.self, from: data) else {
            return
        }
        source = file.source
        note = file.note
        updated = file.updated
        for entry in file.days {
            guard let key = CalendarMath.dayKey(from: entry.date) else { continue }
            switch entry.type {
            case "off":
                badges[key] = .rest
            case "work":
                badges[key] = .work
            default:
                continue
            }
            names[key] = entry.name
        }
    }

    func badge(for date: Date) -> HolidayBadge? {
        badges[CalendarMath.dayKey(date)]
    }

    func name(for date: Date) -> String? {
        names[CalendarMath.dayKey(date)]
    }
}
