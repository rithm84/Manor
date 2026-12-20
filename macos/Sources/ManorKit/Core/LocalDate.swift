import Foundation

/// Account-local calendar dates as the backend stores them (`YYYY-MM-DD`).
public enum LocalDate {
  public static func string(from date: Date, in timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = timeZone
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: date)
  }

  /// Midnight at the start of `string` in `timeZone`.
  public static func date(from string: String, in timeZone: TimeZone) -> Date? {
    let formatter = DateFormatter()
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = timeZone
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.date(from: string)
  }

  /// `string` moved by `days` calendar days.
  public static func adding(_ days: Int, to string: String) -> String {
    let utc = TimeZone(identifier: "UTC")!
    guard let date = date(from: string, in: utc) else { return string }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = utc
    return Self.string(from: calendar.date(byAdding: .day, value: days, to: date) ?? date, in: utc)
  }
}
