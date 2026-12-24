import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Display choices only. Demo owns a separate, nonpersistent instance.
class DisplayPreferences extends ChangeNotifier {
  static const storageKey = 'ronicDisplayPreferencesV1';
  final bool persistent;
  final Map<String, Object> _values = {};
  Future<void> _pending = Future.value();
  Future<void>? _initialization;
  bool ready = false, _disposed = false;
  DisplayPreferences({this.persistent = true});

  Future<void> initialize() => _initialization ??= _load();

  Future<void> _load() async {
    if (persistent) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(storageKey);
        final decoded = raw == null ? null : jsonDecode(raw);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            if (entry.key is String &&
                (entry.value is bool || entry.value is int)) {
              // A choice made while loading takes precedence.
              _values.putIfAbsent(entry.key as String, () => entry.value);
            }
          }
        }
      } catch (_) {
        // Invalid/absent preferences leave readable defaults in place.
      }
    }
    ready = true;
    if (!_disposed) notifyListeners();
  }

  int integer(String key, int fallback, List<int> allowed) {
    final value = _values[key];
    return value is int && allowed.contains(value) ? value : fallback;
  }

  bool flag(String key, {bool fallback = false}) =>
      _values[key] is bool ? _values[key] as bool : fallback;

  Future<void> set(String key, Object value) {
    assert(value is int || value is bool);
    _values[key] = value;
    if (!_disposed) notifyListeners();
    if (!persistent) return Future.value();
    final operation = _pending.catchError((Object _) {}).then((_) async {
      await initialize();
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setString(storageKey, jsonEncode(_values))) {
        throw StateError('Preferința de afișare nu a putut fi salvată.');
      }
    });
    // Keep ordered writes alive after a storage failure, without an unhandled
    // error on the queue itself. The caller still receives this write's error.
    _pending = operation.catchError((Object _) {});
    return operation;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class DisplayPreferencesScope extends InheritedNotifier<DisplayPreferences> {
  const DisplayPreferencesScope(
      {super.key,
      required DisplayPreferences preferences,
      required super.child})
      : super(notifier: preferences);

  static DisplayPreferences? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DisplayPreferencesScope>()
      ?.notifier;
}

void rememberDisplayChoice(BuildContext context, String key, Object value) {
  final preferences = DisplayPreferencesScope.maybeOf(context);
  if (preferences == null) return;
  unawaited(preferences.set(key, value).catchError((Object error) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text(
              'Preferința este valabilă acum, dar nu s-a salvat: $error')));
    }
  }));
}

/// Shared expansion styling and persistence, independent of battery parameters.
class RememberedExpansionTile extends StatelessWidget {
  final String preferenceKey;
  final Widget title;
  final Widget? subtitle;
  final List<Widget> children;
  const RememberedExpansionTile(
      {super.key,
      required this.preferenceKey,
      required this.title,
      this.subtitle,
      required this.children});

  @override
  Widget build(BuildContext context) {
    final preferences = DisplayPreferencesScope.maybeOf(context);
    return ExpansionTile(
        key: PageStorageKey('expanded-$preferenceKey-${preferences?.ready}'),
        initiallyExpanded:
            preferences?.flag('expanded.$preferenceKey') ?? false,
        title: title,
        subtitle: subtitle,
        onExpansionChanged: (value) =>
            rememberDisplayChoice(context, 'expanded.$preferenceKey', value),
        children: children);
  }
}
