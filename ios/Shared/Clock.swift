import Foundation

/// Minute arithmetic in the device's local time zone (DST- and travel-aware via Calendar.current).
enum Clock {
    static func minuteOfDay(_ date: Date, calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func startOfMinute(_ date: Date, calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .minute, for: date)?.start ?? date
    }

    static func nextMinute(after date: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .minute, value: 1, to: startOfMinute(date, calendar: calendar)) ?? date.addingTimeInterval(60)
    }

    /// Days since the reference date in local time; used to vary deterministic choices day to day.
    static func dayNumber(_ date: Date, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: date)
        return Int((start.timeIntervalSinceReferenceDate / 86_400).rounded())
    }

    static func format(_ date: Date, hour12: Bool, seconds: Bool, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute, .second], from: date)
        return format(hour: c.hour ?? 0, minute: c.minute ?? 0, second: seconds ? (c.second ?? 0) : nil, hour12: hour12)
    }

    static func format(minute: Int, hour12: Bool) -> String {
        format(hour: minute / 60, minute: minute % 60, second: nil, hour12: hour12)
    }

    static func format(hour: Int, minute: Int, second: Int?, hour12: Bool) -> String {
        let mm = String(format: "%02d", minute)
        let ss = second.map { String(format: ":%02d", $0) } ?? ""
        if hour12 {
            let h = hour % 12 == 0 ? 12 : hour % 12
            return "\(h):\(mm)\(ss) \(hour < 12 ? "AM" : "PM")"
        }
        return String(format: "%02d", hour) + ":\(mm)\(ss)"
    }

    private static let ones = ["", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven",
                               "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
    private static let tens = ["", "", "twenty", "thirty", "forty", "fifty"]

    static func words(_ n: Int) -> String {
        if n < 20 { return ones[n] }
        let t = tens[n / 10]
        return n % 10 == 0 ? t : "\(t)-\(ones[n % 10])"
    }

    /// "twenty-three minutes to five in the afternoon" — the honest fallback when a minute has no quotation.
    static func timeInWords(_ minute: Int) -> String {
        let h24 = minute / 60
        let m = minute % 60
        if m == 0 && h24 == 0 { return "midnight" }
        if m == 0 && h24 == 12 { return "noon" }
        func dial(_ h: Int) -> String {
            let x = ((h % 24) + 24) % 24
            if x == 0 { return "midnight" }
            if x == 12 { return "noon" }
            return words(x % 12)
        }
        func period(_ h: Int) -> String {
            let x = ((h % 24) + 24) % 24
            if x == 0 || x == 12 { return "" }
            if x < 12 { return " in the morning" }
            if x < 18 { return " in the afternoon" }
            return x < 21 ? " in the evening" : " at night"
        }
        switch m {
        case 0: return "\(dial(h24)) o’clock\(period(h24))"
        case 15: return "a quarter past \(dial(h24))\(period(h24))"
        case 30: return "half past \(dial(h24))\(period(h24))"
        case 45: return "a quarter to \(dial(h24 + 1))\(period(h24 + 1))"
        case 1..<30: return "\(words(m)) minute\(m == 1 ? "" : "s") past \(dial(h24))\(period(h24))"
        default:
            let to = 60 - m
            return "\(words(to)) minute\(to == 1 ? "" : "s") to \(dial(h24 + 1))\(period(h24 + 1))"
        }
    }
}
