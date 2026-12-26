import 'dart:math';
import 'protocol.dart';

class AlertSettings {
  final bool enabled, fullCharge;
  final bool notifyLowSoc,
      notifyLowTemperature,
      notifyHighTemperature,
      notifyCellDelta,
      notifyConnectionLoss;
  final int lowSoc, lostSeconds;
  final double lowTemperature, highTemperature, cellDeltaMv;
  const AlertSettings(
      {this.enabled = false,
      this.fullCharge = false,
      this.notifyLowSoc = true,
      this.notifyLowTemperature = true,
      this.notifyHighTemperature = true,
      this.notifyCellDelta = true,
      this.notifyConnectionLoss = true,
      this.lowSoc = 20,
      this.lowTemperature = 5,
      this.highTemperature = 55,
      this.cellDeltaMv = 100,
      this.lostSeconds = 30});

  Map<String, Object> toJson() => {
        'enabled': enabled,
        'fullCharge': fullCharge,
        'notifyLowSoc': notifyLowSoc,
        'notifyLowTemperature': notifyLowTemperature,
        'notifyHighTemperature': notifyHighTemperature,
        'notifyCellDelta': notifyCellDelta,
        'notifyConnectionLoss': notifyConnectionLoss,
        'lowSoc': lowSoc,
        'lowTemperature': lowTemperature,
        'highTemperature': highTemperature,
        'cellDeltaMv': cellDeltaMv,
        'lostSeconds': lostSeconds
      };
  factory AlertSettings.fromJson(Map<String, dynamic> j) => AlertSettings(
      enabled: j['enabled'] == true,
      fullCharge: j['fullCharge'] == true,
      notifyLowSoc: j['notifyLowSoc'] != false,
      notifyLowTemperature: j['notifyLowTemperature'] != false,
      notifyHighTemperature: j['notifyHighTemperature'] != false,
      notifyCellDelta: j['notifyCellDelta'] != false,
      notifyConnectionLoss: j['notifyConnectionLoss'] != false,
      lowSoc: (j['lowSoc'] as int? ?? 20).clamp(1, 99),
      lowTemperature:
          (j['lowTemperature'] as num? ?? 5).toDouble().clamp(-40, 50),
      highTemperature:
          (j['highTemperature'] as num? ?? 55).toDouble().clamp(0, 100),
      cellDeltaMv: (j['cellDeltaMv'] as num? ?? 100).toDouble().clamp(10, 1000),
      lostSeconds: (j['lostSeconds'] as int? ?? 30).clamp(10, 300));

  bool get hasNotifications =>
      fullCharge ||
      notifyLowSoc ||
      notifyLowTemperature ||
      notifyHighTemperature ||
      notifyCellDelta ||
      notifyConnectionLoss;

  bool notifies(String kind) => switch (kind) {
        'fullCharge' => fullCharge,
        'soc' => notifyLowSoc,
        'lowTemperature' => notifyLowTemperature,
        'temperature' => notifyHighTemperature,
        'delta' => notifyCellDelta,
        'connection' => notifyConnectionLoss,
        _ => false,
      };
}

class BatteryAlert {
  final String kind, message;
  final bool active;
  const BatteryAlert(this.kind, this.message, {this.active = true});
}

/// Stateful, per-device episodes. A warning is sent once until recovery.
/// App thresholds do not write to the battery's hardware protection settings.
class AlertEngine {
  final _since = <String, DateTime>{};
  final _active = <String>{};
  final _messages = <String, String>{};
  List<BatteryAlert> get activeAlerts => List.unmodifiable([
        for (final kind in _active) BatteryAlert(kind, _messages[kind] ?? kind),
      ]);
  final _lastSent = <String, DateTime>{};
  DateTime? _lastConnected;
  bool _armed = false;
  List<BatteryAlert> evaluate(AlertSettings settings, DateTime now,
      {BatterySample? sample,
      required bool connected,
      bool monitoring = true,
      Duration maxSampleAge = const Duration(seconds: 90),
      Duration connectionGrace = Duration.zero}) {
    final result = <BatteryAlert>[];
    if (!settings.enabled || !monitoring) {
      for (final kind in _active) {
        result.add(BatteryAlert(kind, 'Monitorizare oprită', active: false));
      }
      _active.clear();
      _messages.clear();
      _since.clear();
      _lastConnected = null;
      _armed = false;
      return result;
    }
    void check(String kind, bool trigger, bool recovered, String text,
        {Duration delay = const Duration(seconds: 5), String? recoveryText}) {
      if (!settings.notifies(kind)) return;
      if (_active.contains(kind)) {
        if (recovered) {
          _active.remove(kind);
          _messages.remove(kind);
          _since.remove(kind);
          result.add(BatteryAlert(kind, recoveryText ?? 'Revenire: $text',
              active: false));
        } else {
          _messages[kind] = text;
        }
        return;
      }
      if (!trigger) {
        _since.remove(kind);
        return;
      }
      final since = _since.putIfAbsent(kind, () => now);
      if (now.difference(since) < delay) return;
      final last = _lastSent[kind];
      if (last != null && now.difference(last) < const Duration(minutes: 10)) {
        return;
      }
      _active.add(kind);
      _messages[kind] = text;
      _lastSent[kind] = now;
      result.add(BatteryAlert(kind, text));
    }

    for (final kind in [
      'fullCharge',
      'soc',
      'lowTemperature',
      'temperature',
      'delta',
      'connection'
    ]) {
      if (!settings.notifies(kind)) {
        _since.remove(kind);
        _messages.remove(kind);
        if (_active.remove(kind)) {
          result.add(BatteryAlert(kind,
              'Notificarea pentru acest tip de alertă a fost dezactivată.',
              active: false));
        }
      }
    }

    // Stale observations must not repeatedly satisfy a threshold.
    final fresh = connected &&
        sample != null &&
        !sample.time.isAfter(now) &&
        now.difference(sample.time) < maxSampleAge;
    if (fresh) {
      _armed = true;
      _lastConnected = sample.time;
      if (settings.fullCharge) {
        check(
            'fullCharge',
            sample.soc == 100 && sample.current >= -.1,
            sample.soc <= 97,
            'Bateria a ajuns la 100%, conform nivelului raportat de BMS.',
            recoveryText:
                'Nivelul bateriei a scăzut la ${sample.soc}%; notificarea de încărcare completă s-a rearmat.');
      }
      check(
          'soc',
          sample.current < -.1 && sample.soc <= settings.lowSoc,
          sample.current > .1 || sample.soc >= min(100, settings.lowSoc + 3),
          'Baterie la ${sample.soc}% în descărcare (prag ${settings.lowSoc}%).',
          recoveryText: sample.current > .1
              ? 'Încărcare începută; alerta de procent la descărcare s-a închis.'
              : 'Nivelul bateriei a revenit la ${sample.soc}%.');
      final temperatures =
          sample.temperatures.where((value) => value.isFinite).toList();
      if (temperatures.isNotEmpty) {
        final coldest = temperatures.reduce(min);
        check(
            'lowTemperature',
            coldest < settings.lowTemperature,
            coldest >= settings.lowTemperature + 2,
            'Temperatură scăzută: cel mai rece senzor ${coldest.toStringAsFixed(1)} °C (prag ${settings.lowTemperature.toStringAsFixed(1)} °C).',
            recoveryText:
                'Temperatura a revenit la ${coldest.toStringAsFixed(1)} °C.');
        final temp = temperatures.reduce(max);
        check(
            'temperature',
            temp >= settings.highTemperature,
            temp <= settings.highTemperature - 3,
            'Temperatură ${temp.toStringAsFixed(1)} °C (prag ${settings.highTemperature} °C)');
      } else {
        // Missing sensors interrupt pending warnings, without pretending that
        // an already observed temperature condition has recovered.
        _since.remove('lowTemperature');
        _since.remove('temperature');
      }
      if (sample.cells.length >= 2) {
        final delta =
            (sample.cells.reduce(max) - sample.cells.reduce(min)) * 1000;
        check(
            'delta',
            delta >= settings.cellDeltaMv,
            delta <= settings.cellDeltaMv - min(20, settings.cellDeltaMv / 5),
            'Diferență celule ${delta.toStringAsFixed(0)} mV (prag ${settings.cellDeltaMv} mV)');
      }
    } else {
      // Require a continuous run of fresh measurements for new warnings.
      _since.removeWhere((key, _) => key != 'connection');
    }
    final lost = _armed &&
        _lastConnected != null &&
        now.difference(_lastConnected!).inSeconds >=
            max(settings.lostSeconds, connectionGrace.inSeconds);
    check('connection', lost, fresh && !lost,
        'Conexiune pierdută; ultima citire nu mai este actuală.',
        delay: Duration.zero);
    return result;
  }
}
