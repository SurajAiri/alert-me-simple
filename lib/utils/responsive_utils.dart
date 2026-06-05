import 'package:flutter/material.dart';

/// Responsive utility class for handling different screen sizes
class Responsive {
  /// Screen breakpoints
  static const double mobileBreakpoint = 600;
  static const double tabletBreakpoint = 900;
  static const double desktopBreakpoint = 1200;

  /// Check if the device is mobile
  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < mobileBreakpoint;

  /// Check if the device is tablet
  static bool isTablet(BuildContext context) =>
      MediaQuery.of(context).size.width >= mobileBreakpoint &&
      MediaQuery.of(context).size.width < tabletBreakpoint;

  /// Check if the device is desktop
  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= desktopBreakpoint;

  /// Get screen width
  static double width(BuildContext context) =>
      MediaQuery.of(context).size.width;

  /// Get screen height
  static double height(BuildContext context) =>
      MediaQuery.of(context).size.height;

  /// Responsive value based on screen size
  static T value<T>(
    BuildContext context, {
    required T mobile,
    T? tablet,
    T? desktop,
  }) {
    if (isDesktop(context) && desktop != null) {
      return desktop;
    } else if (isTablet(context) && tablet != null) {
      return tablet;
    } else {
      return mobile;
    }
  }

  /// Responsive padding
  static double padding(BuildContext context) =>
      value(context, mobile: 16.0, tablet: 24.0, desktop: 32.0);

  /// Responsive card padding
  static double cardPadding(BuildContext context) =>
      value(context, mobile: 20.0, tablet: 28.0, desktop: 32.0);

  /// Responsive SliverAppBar expanded height
  static double sliverAppBarHeight(BuildContext context) =>
      value(context, mobile: 140.0, tablet: 160.0, desktop: 180.0);

  /// Responsive font size for headlines
  static double headlineFontSize(BuildContext context) =>
      value(context, mobile: 28.0, tablet: 32.0, desktop: 36.0);

  /// Responsive font size for titles
  static double titleFontSize(BuildContext context) =>
      value(context, mobile: 20.0, tablet: 22.0, desktop: 24.0);

  /// Responsive font size for body text
  static double bodyFontSize(BuildContext context) =>
      value(context, mobile: 14.0, tablet: 15.0, desktop: 16.0);

  /// Responsive icon size
  static double iconSize(BuildContext context) =>
      value(context, mobile: 24.0, tablet: 28.0, desktop: 32.0);

  /// Responsive logo size
  static double logoSize(BuildContext context) =>
      value(context, mobile: 100.0, tablet: 120.0, desktop: 140.0);

  /// Max width for form cards (prevents overly wide forms on large screens)
  static double maxFormWidth(BuildContext context) =>
      value(context, mobile: double.infinity, tablet: 500.0, desktop: 600.0);

  /// Responsive spacing between elements
  static double spacing(BuildContext context) =>
      value(context, mobile: 12.0, tablet: 16.0, desktop: 20.0);

  /// Responsive button height
  static double buttonHeight(BuildContext context) =>
      value(context, mobile: 48.0, tablet: 52.0, desktop: 56.0);

  /// Scale factor based on screen width (useful for custom scaling)
  static double scaleFactor(BuildContext context) {
    final screenWidth = width(context);
    if (screenWidth < mobileBreakpoint) {
      return 1.0;
    } else if (screenWidth < tabletBreakpoint) {
      return 1.15;
    } else if (screenWidth < desktopBreakpoint) {
      return 1.25;
    } else {
      return 1.4;
    }
  }

  /// Responsive horizontal padding for content
  static EdgeInsets contentPadding(BuildContext context) =>
      EdgeInsets.symmetric(
        horizontal: padding(context),
        vertical: padding(context) * 0.75,
      );

  /// Responsive card constraints
  static BoxConstraints cardConstraints(BuildContext context) => BoxConstraints(
    maxWidth: value(
      context,
      mobile: double.infinity,
      tablet: 600.0,
      desktop: 700.0,
    ),
  );
}
