import ManorKit
import SwiftUI

// Shared with the iPhone app (ios/): Home's colorways and the context icons' symbols.

/// The semantic colorways Home's pills, columns, and contexts use, each a foreground and a tint.
enum HomeTone: Hashable {
  case overdue, today, tomorrow, week, neutral, success, gold, info, plum, forest

  var foreground: Color {
    switch self {
    case .overdue: return Palette.pillOverdue
    case .today: return Palette.pillToday
    case .tomorrow: return Palette.pillTomorrow
    case .week: return Palette.pillWeek
    case .neutral: return Palette.inkMuted
    case .success: return Palette.success
    case .gold: return Palette.gold
    case .info: return Palette.frozenInfo
    case .plum: return Palette.thisWeekPlum
    case .forest: return Palette.forest
    }
  }

  var tint: Color {
    switch self {
    case .overdue: return Palette.pillOverdueTint
    case .today: return Palette.pillTodayTint
    case .tomorrow: return Palette.pillTomorrowTint
    case .week: return Palette.pillWeekTint
    case .neutral: return Palette.surfaceSoft
    case .success: return Palette.successSoft
    case .gold: return Palette.goldSoft
    case .info: return Palette.frozenInfoTint
    case .plum: return Palette.thisWeekPlumTint
    case .forest: return Palette.forestSoft
    }
  }

  /// The solid fill of a group pill (column headers, context groups).
  var solid: Color {
    switch self {
    case .neutral: return Palette.inkMuted
    default: return foreground
    }
  }

  init(_ bucket: TaskBucket?) {
    switch bucket {
    case .overdue: self = .overdue
    case .today: self = .today
    case .tomorrow: self = .tomorrow
    case .week: self = .week
    case nil: self = .neutral
    }
  }

  init(_ color: ContextColor) {
    switch color {
    case .forest: self = .forest
    case .success: self = .success
    case .gold: self = .gold
    case .info: self = .info
    case .plum: self = .plum
    case .today: self = .today
    }
  }

  init(_ estimate: TaskEstimate) {
    switch estimate {
    case .quarterHour: self = .success
    case .halfHour: self = .forest
    case .hour: self = .info
    case .twoHours: self = .gold
    case .threeHours: self = .plum
    case .fourHours: self = .overdue
    }
  }

  init(_ priority: TaskPriority) {
    switch priority {
    case .low: self = .neutral
    case .medium: self = .today
    case .high: self = .overdue
    }
  }

  init(_ status: TaskStatus) {
    switch status {
    case .notStarted: self = .neutral
    case .inProgress: self = .info
    case .done: self = .success
    }
  }
}

extension ContextIcon {
  /// The SF Symbol drawn for each context icon.
  var systemImage: String {
    switch self {
    case .bookOpen: return "book"
    case .graduationCap: return "graduationcap"
    case .library: return "books.vertical"
    case .notebookTabs: return "text.book.closed"
    case .brain: return "brain"
    case .calculator: return "function"
    case .briefcase: return "briefcase"
    case .laptop: return "laptopcomputer"
    case .rocket: return "paperplane"
    case .presentation: return "rectangle.on.rectangle"
    case .landmark: return "building.columns"
    case .badgeDollarSign: return "dollarsign.circle"
    case .house: return "house"
    case .heart: return "heart"
    case .users: return "person.2"
    case .shoppingBag: return "bag"
    case .utensils: return "fork.knife"
    case .car: return "car"
    case .code: return "chevron.left.forwardslash.chevron.right"
    case .terminal: return "terminal"
    case .gitBranch: return "arrow.triangle.branch"
    case .bug: return "ladybug"
    case .database: return "cylinder.split.1x2"
    case .cpu: return "cpu"
    case .target: return "target"
    case .trophy: return "trophy"
    case .dumbbell: return "dumbbell"
    case .activity: return "waveform.path.ecg"
    case .flame: return "flame"
    case .mountain: return "mountain.2"
    case .sparkles: return "sparkles"
    case .palette: return "paintpalette"
    case .music: return "music.note"
    case .camera: return "camera"
    case .plane: return "airplane"
    case .globe: return "globe"
    }
  }
}
