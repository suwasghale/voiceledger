/// Screen-size classes used to make layouts responsive.
///
/// The widths follow the Material 3 "window size classes"
/// (https://m3.material.io/foundations/layout/applying-layout/window-size-classes):
/// a phone in portrait is *compact*, a phone in landscape or a small tablet is
/// *medium*, a big tablet in landscape is *expanded*.
enum ScreenSize {
  /// Less than 600 dp wide: phone in portrait.
  compact,

  /// 600–839 dp wide: phone in landscape, tablet in portrait.
  medium,

  /// 840 dp or wider: tablet in landscape.
  expanded,
}

/// Helper that converts a width in logical pixels (dp) into a [ScreenSize].
abstract final class Breakpoints {
  /// Smallest width that counts as [ScreenSize.medium].
  static const double medium = 600;

  /// Smallest width that counts as [ScreenSize.expanded].
  static const double expanded = 840;

  /// Below this height (e.g. a phone in landscape) we use compact controls.
  static const double shortHeight = 480;

  /// Returns the size class for a screen (or widget) that is [width] dp wide.
  static ScreenSize fromWidth(double width) {
    if (width >= expanded) return ScreenSize.expanded;
    if (width >= medium) return ScreenSize.medium;
    return ScreenSize.compact;
  }
}
