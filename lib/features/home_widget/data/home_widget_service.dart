import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:sistema/core/config/build_flags.dart';
import 'package:sistema/features/game/domain/world.dart';

/// Передаёт данные виджету через App Group.
class HomeWidgetService {
  static const _channel = MethodChannel('sistema/app_group');
  static const _widgetName = 'SistemaWidget';

  String? _group;
  var _disabled = !BuildFlags.widget;
  String? _lastSent;

  Future<void> update(World world) async {
    if (_disabled) return;
    try {
      // SideStore дописывает к App Group идентификатор команды, поэтому
      // настоящее имя группы знает только нативная сторона.
      final group = _group ??= await _channel.invokeMethod<String>('resolve');
      if (group == null) {
        _disabled = true;
        return;
      }
      final game = world.game;
      final today = world.todayResult;
      final left = today.categories.length - today.doneCount;
      final values = <String, Object>{
        'level': game.level,
        'rank': game.rank.short,
        'streak': game.streak,
        'left': today.isRest ? 0 : left,
        'total': today.categories.length,
        'progress': game.progress.fraction,
        // По этой дате виджет понимает, что наступил новый день.
        'dayEnds': world.clock.endOf(world.today).millisecondsSinceEpoch / 1000,
      };
      if (values.toString() == _lastSent) return;
      await HomeWidget.setAppGroupId(group);
      for (final MapEntry(:key, :value) in values.entries) {
        await HomeWidget.saveWidgetData<Object>(key, value);
      }
      await HomeWidget.updateWidget(iOSName: _widgetName);
      _lastSent = values.toString();
    } on PlatformException {
      _disabled = true;
    } on MissingPluginException {
      _disabled = true;
    }
  }
}
