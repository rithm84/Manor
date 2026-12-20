import SwiftUI
import UIKit

/// iPhone type follows Dynamic Type: SF Pro text styles for interface and body text, Outfit for page and section
/// titles (scaled with the style it stands in for), SF Mono for code. Nothing goes below the footnote style (13 pt
/// at the default size), so no text is under 12 pt.
extension Font {
  /// Outfit at a text style's size, scaling with Dynamic Type.
  static func display(_ style: Font.TextStyle = .title2, weight: Font.Weight = .semibold) -> Font {
    .custom("Outfit", size: displaySize(style), relativeTo: style).weight(weight)
  }

  private static func displaySize(_ style: Font.TextStyle) -> CGFloat {
    switch style {
    case .largeTitle: 34
    case .title: 28
    case .title2: 22
    case .title3: 20
    case .headline: 17
    default: 17
    }
  }

  /// Code and code-like values.
  static func code(_ style: Font.TextStyle = .footnote) -> Font { .system(style, design: .monospaced) }
}

extension View {
  /// Tabular numerals for comparable statistics, times, and counts.
  func tabular() -> some View { monospacedDigit() }
}

/// Navigation bar titles in Outfit, like the Mac's page titles. Set once at launch through the bar's appearance, since
/// SwiftUI has no modifier for the title's font.
enum NavigationTitleStyle {
  static func apply() {
    let bar = UINavigationBar.appearance()
    bar.largeTitleTextAttributes = [.font: outfit(34, weight: .bold, style: .largeTitle)]
    bar.titleTextAttributes = [.font: outfit(17, weight: .semibold, style: .headline)]
  }

  private static func outfit(_ size: CGFloat, weight: UIFont.Weight, style: UIFont.TextStyle) -> UIFont {
    let descriptor = UIFontDescriptor(fontAttributes: [.family: "Outfit", .traits: [UIFontDescriptor.TraitKey.weight: weight]])
    return UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: descriptor, size: size))
  }
}
