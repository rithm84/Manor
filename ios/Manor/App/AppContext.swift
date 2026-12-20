import ManorKit
import Observation
import SwiftUI
import UIKit

/// Everything a signed-in screen needs: the gateway, the account, and toasts. The shared stores from the Mac app
/// (Home, Habits, Mood and Focus, Jobs, Bookmarks) take this same API.
@MainActor
@Observable
public final class AppContext {
  public let session: ManorSession
  public let gateway: Gateway
  public let toasts: ToastCenter
  public var account: ManorAccount
  /// The timer belongs to the signed-in account, so it keeps time whichever tab is open.
  let pomodoro = PomodoroStore()
  /// The running or paused session's countdown, which the shared store keeps current.
  var pomodoroBadge: (text: String, paused: Bool)?

  public init(session: ManorSession, gateway: Gateway, account: ManorAccount, toasts: ToastCenter) {
    self.session = session
    self.gateway = gateway
    self.account = account
    self.toasts = toasts
  }

  public var timeZone: TimeZone { account.timeZone }

  /// A Gregorian calendar in the account's saved time zone, weeks starting Monday.
  public var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = account.timeZone
    calendar.firstWeekday = 2
    return calendar
  }

  /// Today's account-local date as `YYYY-MM-DD`.
  public var today: String { LocalDate.string(from: Date(), in: account.timeZone) }

  /// The account-local time as `HH:mm`.
  public var nowTime: String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = account.timeZone
    formatter.dateFormat = "HH:mm"
    return formatter.string(from: Date())
  }

  public func openExternal(_ url: URL) { UIApplication.shared.open(url) }
}
