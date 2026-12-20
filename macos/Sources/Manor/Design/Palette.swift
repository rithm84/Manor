// Manor's color roles, originally generated from the web tokens. Light and dark are tuned independently and every
// text and control pairing is checked for WCAG contrast (4.5:1 text, 3:1 control edges) in both themes.
// The color values are shared with the iPhone app (ios/), which compiles this file with UIKit.
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif
import SwiftUI

extension Color {
  #if canImport(AppKit)
  fileprivate static func manor(_ light: (Double, Double, Double, Double), _ dark: (Double, Double, Double, Double), contrastBoost: Double = 0) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
      let isDark = appearance.bestMatch(from: [.darkAqua, .aqua, .accessibilityHighContrastDarkAqua, .accessibilityHighContrastAqua])
        .map { $0 == .darkAqua || $0 == .accessibilityHighContrastDarkAqua } ?? false
      var v = isDark ? dark : light
      // Increase Contrast pulls text, borders, and hairlines toward full contrast and makes them opaque.
      if contrastBoost > 0, NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {
        let target = isDark ? 1.0 : 0.0
        v = (v.0 + (target - v.0) * contrastBoost, v.1 + (target - v.1) * contrastBoost, v.2 + (target - v.2) * contrastBoost, 1)
      }
      return NSColor(srgbRed: v.0, green: v.1, blue: v.2, alpha: v.3)
    })
  }
  #else
  fileprivate static func manor(_ light: (Double, Double, Double, Double), _ dark: (Double, Double, Double, Double), contrastBoost: Double = 0) -> Color {
    Color(uiColor: UIColor { traits in
      let isDark = traits.userInterfaceStyle == .dark
      var v = isDark ? dark : light
      // Increase Contrast pulls text, borders, and hairlines toward full contrast and makes them opaque.
      if contrastBoost > 0, traits.accessibilityContrast == .high {
        let target = isDark ? 1.0 : 0.0
        v = (v.0 + (target - v.0) * contrastBoost, v.1 + (target - v.1) * contrastBoost, v.2 + (target - v.2) * contrastBoost, 1)
      }
      return UIColor(red: v.0, green: v.1, blue: v.2, alpha: v.3)
    })
  }
  #endif
}

/// Manor's colour roles.
public enum Palette {
  public static let secondary = Color.manor((0.1804, 0.4431, 0.4235, 1.000), (0.5137, 0.7647, 0.7255, 1.000))
  public static let secondaryTint = Color.manor((0.9020, 0.9490, 0.9373, 1.000), (0.1294, 0.2275, 0.2157, 1.000))
  public static let onPrimary = Color.manor((1.0000, 1.0000, 1.0000, 1.000), (0.1569, 0.0824, 0.1961, 1.000))
  public static let onDanger = Color.manor((1.0000, 1.0000, 1.0000, 1.000), (0.1961, 0.1020, 0.1255, 1.000))
  public static let overlayBackdrop = Color.manor((0.1176, 0.0902, 0.1490, 0.350), (0.0000, 0.0000, 0.0000, 0.550))
  public static let surfaceCanvas = Color.manor((1.0000, 1.0000, 1.0000, 1.000), (0.0980, 0.0941, 0.1137, 1.000))
  public static let surfacePaper = Color.manor((0.9647, 0.9647, 0.9725, 1.000), (0.1255, 0.1216, 0.1451, 1.000))
  public static let surfaceSoft = Color.manor((0.9373, 0.9294, 0.9490, 1.000), (0.1882, 0.1725, 0.2157, 1.000))
  public static let surfaceHover = Color.manor((0.9176, 0.9020, 0.9373, 1.000), (0.2235, 0.1961, 0.2510, 1.000))
  public static let surfaceSelected = Color.manor((0.8941, 0.8588, 0.9176, 1.000), (0.2667, 0.2000, 0.3098, 1.000))
  public static let surfaceSelectedHover = Color.manor((0.8784, 0.8431, 0.9098, 1.000), (0.2863, 0.2157, 0.3255, 1.000))
  public static let surfaceCard = Color.manor((1.0000, 1.0000, 1.0000, 1.000), (0.1412, 0.1333, 0.1647, 1.000))
  public static let surfaceStrong = Color.manor((0.8667, 0.8471, 0.8902, 1.000), (0.2745, 0.2510, 0.3098, 1.000))
  public static let ink = Color.manor((0.1451, 0.1333, 0.1647, 1.000), (0.9529, 0.9373, 0.9686, 1.000))
  public static let inkBody = Color.manor((0.2745, 0.2588, 0.3020, 1.000), (0.8314, 0.8078, 0.8627, 1.000), contrastBoost: 0.35)
  public static let inkMuted = Color.manor((0.3843, 0.3529, 0.4235, 1.000), (0.7255, 0.6863, 0.7686, 1.000), contrastBoost: 0.4)
  public static let hairline = Color.manor((0.9098, 0.9020, 0.9294, 1.000), (0.2118, 0.1922, 0.2431, 1.000), contrastBoost: 0.3)
  public static let hairlineStrong = Color.manor((0.8275, 0.8078, 0.8588, 1.000), (0.3216, 0.2863, 0.3686, 1.000), contrastBoost: 0.35)
  public static let controlBorder = Color.manor((0.5529, 0.5176, 0.5922, 1.000), (0.5333, 0.4824, 0.5804, 1.000), contrastBoost: 0.4)
  public static let primary = Color.manor((0.4588, 0.3137, 0.5608, 1.000), (0.7608, 0.6078, 0.8627, 1.000))
  public static let primaryHover = Color.manor((0.3882, 0.2510, 0.4745, 1.000), (0.8196, 0.6784, 0.9059, 1.000))
  public static let primaryActive = Color.manor((0.3333, 0.2000, 0.4118, 1.000), (0.7216, 0.5333, 0.8353, 1.000))
  public static let primaryTint = Color.manor((0.9255, 0.8706, 0.9608, 1.000), (0.2353, 0.1686, 0.2824, 1.000))
  public static let forest = Color.manor((0.1922, 0.3608, 0.2392, 1.000), (0.6431, 0.8392, 0.7059, 1.000))
  public static let forestSoft = Color.manor((0.8588, 0.9255, 0.8784, 1.000), (0.1686, 0.2588, 0.2000, 1.000))
  public static let completion = Color.manor((0.1725, 0.3922, 0.2510, 1.000), (0.6118, 0.8353, 0.6784, 1.000))
  public static let completionSoft = Color.manor((0.5729, 0.7045, 0.6182, 1.000), (0.4196, 0.6000, 0.4784, 1.000))
  public static let completionTint = Color.manor((0.8588, 0.9255, 0.8784, 1.000), (0.1686, 0.2588, 0.2000, 1.000))
  public static let todayWarning = Color.manor((0.4667, 0.3333, 0.0235, 1.000), (0.8902, 0.7412, 0.4235, 1.000))
  public static let todayWarningTint = Color.manor((0.9608, 0.9020, 0.7490, 1.000), (0.2314, 0.1922, 0.1255, 1.000))
  public static let tomorrowGold = Color.manor((0.4039, 0.3686, 0.0980, 1.000), (0.8784, 0.8157, 0.5725, 1.000))
  public static let tomorrowGoldTint = Color.manor((0.9333, 0.9020, 0.7451, 1.000), (0.2745, 0.2353, 0.1412, 1.000))
  public static let overdueError = Color.manor((0.6235, 0.2157, 0.2588, 1.000), (1.0000, 0.6706, 0.7098, 1.000))
  public static let overdueErrorTint = Color.manor((0.9686, 0.8745, 0.8902, 1.000), (0.3176, 0.1725, 0.2078, 1.000))
  public static let frozenInfo = Color.manor((0.2078, 0.3725, 0.4941, 1.000), (0.6627, 0.8039, 0.9255, 1.000))
  public static let frozenInfoTint = Color.manor((0.8627, 0.9137, 0.9529, 1.000), (0.1725, 0.2510, 0.3176, 1.000))
  public static let thisWeekPlum = Color.manor((0.4000, 0.2745, 0.4667, 1.000), (0.8392, 0.7098, 0.9137, 1.000))
  public static let thisWeekPlumTint = Color.manor((0.9176, 0.8706, 0.9412, 1.000), (0.2588, 0.1882, 0.3059, 1.000))
  public static let streak = Color.manor((0.7460, 0.2862, 0.0386, 1.000), (1.0000, 0.6039, 0.3843, 1.000))  // light deepened to 4.6:1 on streakTint
  public static let streakDeep = Color.manor((0.8510, 0.2824, 0.0588, 1.000), (0.9333, 0.5020, 0.2863, 1.000))
  public static let streakGlow = Color.manor((1.0000, 0.5725, 0.1686, 1.000), (1.0000, 0.7098, 0.4392, 1.000))
  public static let streakCore = Color.manor((1.0000, 0.8314, 0.2314, 1.000), (1.0000, 0.8588, 0.5333, 1.000))
  public static let streakTint = Color.manor((1.0000, 0.9569, 0.9020, 1.000), (0.2510, 0.1765, 0.1333, 1.000))
  public static let scaleAwful = Color.manor((0.4745, 0.3216, 0.5608, 1.000), (0.7725, 0.6353, 0.8510, 1.000))
  public static let scaleAwfulTint = Color.manor((0.9725, 0.8902, 0.9059, 1.000), (0.2118, 0.1686, 0.2510, 1.000))
  public static let scaleBad = Color.manor((0.5020, 0.3569, 0.5412, 1.000), (0.7725, 0.6706, 0.7882, 1.000))
  public static let scaleBadTint = Color.manor((0.9686, 0.9137, 0.8784, 1.000), (0.2118, 0.1804, 0.2392, 1.000))
  public static let scaleNeutral = Color.manor((0.4314, 0.4078, 0.4627, 1.000), (0.7216, 0.6941, 0.7529, 1.000))
  public static let scaleNeutralTint = Color.manor((0.9373, 0.9294, 0.9176, 1.000), (0.1882, 0.1765, 0.2078, 1.000))
  public static let scaleGood = Color.manor((0.2941, 0.4431, 0.4745, 1.000), (0.6039, 0.7451, 0.7804, 1.000))
  public static let scaleGoodTint = Color.manor((0.9255, 0.9451, 0.8745, 1.000), (0.1490, 0.2157, 0.2392, 1.000))
  public static let scaleGreat = Color.manor((0.1961, 0.4353, 0.4745, 1.000), (0.5451, 0.7725, 0.8000, 1.000))
  public static let scaleGreatTint = Color.manor((0.8902, 0.9373, 0.9098, 1.000), (0.1373, 0.2196, 0.2314, 1.000))
  public static let scaleLockedout = Color.manor((0.4824, 0.3373, 0.5255, 1.000), (0.7804, 0.6275, 0.8235, 1.000))
  public static let scaleLockedoutTint = Color.manor((0.9412, 0.9059, 0.9490, 1.000), (0.2196, 0.1647, 0.2471, 1.000))
  public static let scaleLow = Color.manor((0.3686, 0.3765, 0.5725, 1.000), (0.6745, 0.6824, 0.8784, 1.000))
  public static let scaleLowTint = Color.manor((0.9137, 0.9137, 0.9569, 1.000), (0.1765, 0.1804, 0.2627, 1.000))
  public static let scaleMedium = Color.manor((0.2941, 0.4196, 0.5569, 1.000), (0.6118, 0.7412, 0.8784, 1.000))
  public static let scaleMediumTint = Color.manor((0.8980, 0.9255, 0.9569, 1.000), (0.1608, 0.2078, 0.2706, 1.000))
  public static let scaleHigh = Color.manor((0.2078, 0.4353, 0.5333, 1.000), (0.5490, 0.7725, 0.8627, 1.000))
  public static let scaleHighTint = Color.manor((0.8863, 0.9294, 0.9490, 1.000), (0.1373, 0.2235, 0.2549, 1.000))
  public static let scaleLockedin = Color.manor((0.1412, 0.3725, 0.4392, 1.000), (0.5059, 0.7765, 0.7686, 1.000))
  public static let scaleLockedinTint = Color.manor((0.8706, 0.9176, 0.9333, 1.000), (0.1255, 0.2314, 0.2275, 1.000))
  public static let scaleResting = Color.manor((0.4235, 0.4039, 0.4353, 1.000), (0.7412, 0.7059, 0.7725, 1.000))
  public static let scaleRestingTint = Color.manor((0.9255, 0.9176, 0.9333, 1.000), (0.1961, 0.1765, 0.2196, 1.000))
  public static let teal = Color.manor((0.1804, 0.4431, 0.4235, 1.000), (0.5137, 0.7647, 0.7255, 1.000))
  public static let amber = Color.manor((0.4667, 0.3333, 0.0235, 1.000), (0.8902, 0.7412, 0.4235, 1.000))
  public static let gold = Color.manor((0.4039, 0.3686, 0.0980, 1.000), (0.8784, 0.8157, 0.5725, 1.000))
  public static let goldSoft = Color.manor((0.9333, 0.9020, 0.7451, 1.000), (0.2745, 0.2353, 0.1412, 1.000))
  public static let success = Color.manor((0.1725, 0.3922, 0.2510, 1.000), (0.6118, 0.8353, 0.6784, 1.000))
  public static let successSoft = Color.manor((0.8588, 0.9255, 0.8784, 1.000), (0.1686, 0.2588, 0.2000, 1.000))
  public static let warning = Color.manor((0.4667, 0.3333, 0.0235, 1.000), (0.8902, 0.7412, 0.4235, 1.000))
  public static let warningSoft = Color.manor((0.9608, 0.9020, 0.7490, 1.000), (0.2314, 0.1922, 0.1255, 1.000))
  public static let error = Color.manor((0.6235, 0.2157, 0.2588, 1.000), (1.0000, 0.6706, 0.7098, 1.000))
  public static let errorSoft = Color.manor((0.9686, 0.8745, 0.8902, 1.000), (0.3176, 0.1725, 0.2078, 1.000))
  public static let link = Color.manor((0.4588, 0.3137, 0.5608, 1.000), (0.7608, 0.6078, 0.8627, 1.000))
  public static let linkHover = Color.manor((0.1451, 0.1333, 0.1647, 1.000), (0.9529, 0.9373, 0.9686, 1.000))
  public static let focusBorder = Color.manor((0.4588, 0.3137, 0.5608, 1.000), (0.7608, 0.6078, 0.8627, 1.000))
  public static let selection = Color.manor((0.9255, 0.8706, 0.9608, 1.000), (0.2353, 0.1686, 0.2824, 1.000))
  public static let scratch = Color.manor((0.1804, 0.4431, 0.4235, 1.000), (0.5137, 0.7647, 0.7255, 1.000))
  public static let scratchTint = Color.manor((0.9020, 0.9490, 0.9373, 1.000), (0.1294, 0.2275, 0.2157, 1.000))
  public static let timelineNow = Color.manor((0.4588, 0.3137, 0.5608, 1.000), (0.7608, 0.6078, 0.8627, 1.000))
  public static let pillOverdue = Color.manor((0.7098, 0.1882, 0.2431, 1.000), (0.9529, 0.6275, 0.6667, 1.000))
  public static let pillOverdueTint = Color.manor((0.9725, 0.8627, 0.8824, 1.000), (0.2235, 0.1412, 0.1608, 1.000))
  public static let chartOa = Color.manor((0.6941, 0.4235, 0.2275, 1.000), (0.8667, 0.6392, 0.4235, 1.000))
  public static let pillToday = Color.manor((0.5804, 0.3412, 0.0784, 1.000), (0.9294, 0.7569, 0.5490, 1.000))
  public static let pillTodayTint = Color.manor((0.9686, 0.8902, 0.7608, 1.000), (0.2235, 0.1765, 0.1255, 1.000))
  public static let pillTomorrow = Color.manor((0.0980, 0.4353, 0.3961, 1.000), (0.5922, 0.8431, 0.7804, 1.000))
  public static let pillTomorrowTint = Color.manor((0.8431, 0.9176, 0.8902, 1.000), (0.1255, 0.2157, 0.1961, 1.000))
  public static let pillWeek = Color.manor((0.4235, 0.2784, 0.5608, 1.000), (0.8039, 0.7137, 0.9255, 1.000))
  public static let pillWeekTint = Color.manor((0.9059, 0.8588, 0.9490, 1.000), (0.1961, 0.1490, 0.2431, 1.000))
  public static let pillText = Color.manor((1.0000, 1.0000, 1.0000, 1.000), (0.1294, 0.0980, 0.1373, 1.000))
  public static let sidebarBackground = Color.manor((0.9647, 0.9647, 0.9725, 1.000), (0.1255, 0.1216, 0.1451, 1.000))
  public static let sidebarBorder = Color.manor((0.9098, 0.9020, 0.9294, 1.000), (0.2118, 0.1922, 0.2431, 1.000), contrastBoost: 0.3)
  /// The selected sidebar row: a neutral pill like the system sidebar's, so the plum symbol carries the accent.
  public static let sidebarSelection = Color.manor((0.0, 0.0, 0.0, 0.085), (1.0, 1.0, 1.0, 0.11))
  /// A hovered sidebar row, quieter than the selection.
  public static let sidebarRowHover = Color.manor((0.0, 0.0, 0.0, 0.045), (1.0, 1.0, 1.0, 0.06))
}
