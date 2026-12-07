import 'package:flutter/widgets.dart';

import 'local_app_data.dart';

class LocalDataScope extends InheritedWidget {
  const LocalDataScope({super.key, required this.data, required super.child});

  final LocalAppData data;

  static LocalAppData of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LocalDataScope>()!.data;

  @override
  bool updateShouldNotify(LocalDataScope oldWidget) =>
      !identical(data, oldWidget.data);
}
