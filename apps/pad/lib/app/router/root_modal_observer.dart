import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 应用级悬浮入口在根导航器弹窗期间让开，避免盖在确认弹窗的遮罩之上。
final rootModalProvider = NotifierProvider<RootModalController, bool>(
  RootModalController.new,
);

class RootModalController extends Notifier<bool> {
  @override
  bool build() => false;

  void update(bool visible) {
    if (ref.mounted && state != visible) state = visible;
  }
}

class RootModalObserver extends NavigatorObserver {
  RootModalObserver(this.controller);

  final RootModalController controller;
  final _popups = <Route<dynamic>>{};
  int _generation = 0;

  void _notify() {
    final generation = ++_generation;
    // Navigator 的通知可能在构建期间发生，帧后再更新应用级浮层。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (generation == _generation) controller.update(_popups.isNotEmpty);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) {
      _popups.add(route);
      _notify();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_popups.remove(route)) _notify();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_popups.remove(route)) _notify();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final removed = _popups.remove(oldRoute);
    final added = newRoute is PopupRoute && _popups.add(newRoute);
    if (removed || added) _notify();
  }
}
