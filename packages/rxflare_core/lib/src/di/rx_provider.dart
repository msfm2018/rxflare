import 'package:flutter/widgets.dart';

import 'rx_di.dart';

/// Widget-scoped dependency provider.
///
/// Automatically registers a dependency when inserted
/// into the widget tree and removes it when disposed.
class RxProvider<T> extends StatefulWidget {
  final T dependency;
  final String? name;
  final Widget child;

  const RxProvider({
    super.key,
    required this.dependency,
    this.name,
    required this.child,
  });

  @override
  State<RxProvider<T>> createState() => _RxProviderState<T>();
}

class _RxProviderState<T> extends State<RxProvider<T>> {
  @override
  void initState() {
    super.initState();
    RxDI.put<T>(widget.dependency, name: widget.name);
  }

  @override
  void didUpdateWidget(covariant RxProvider<T> oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.name == widget.name &&
        identical(oldWidget.dependency, widget.dependency)) {
      return;
    }

    final sameInstance = identical(oldWidget.dependency, widget.dependency);
    try {
      // A provider owns the registered instance. Dispose a replaced instance,
      // but preserve it when only its registration name changes.
      RxDI.delete<T>(name: oldWidget.name, dispose: !sameInstance);
    } finally {
      RxDI.put<T>(widget.dependency, name: widget.name);
    }
  }

  @override
  void dispose() {
    try {
      RxDI.delete<T>(name: widget.name);
    } finally {
      super.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
