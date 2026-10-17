import 'package:flutter/widgets.dart';

import 'analytics_controller.dart';

class AnalyticsScope extends InheritedNotifier<AnalyticsController> {
  const AnalyticsScope({
    super.key,
    required AnalyticsController controller,
    required super.child,
  }) : super(notifier: controller);

  static AnalyticsController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AnalyticsScope>()?.notifier;
}
