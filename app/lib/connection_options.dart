enum ConnectionProtocol { jbd, bmsMonitoring10, bmsMonitoring12, bestway }

/// A tested read profile, not a declaration of hardware identity or write access.
class BatteryConnectionOptions {
  final ConnectionProtocol protocol;
  final bool preferResponse;
  const BatteryConnectionOptions(this.protocol, {this.preferResponse = false});
  bool get isJbd => protocol == ConnectionProtocol.jbd;
  int? get monitoringVariant => switch (protocol) {
        ConnectionProtocol.jbd => null,
        ConnectionProtocol.bmsMonitoring10 => 0x10,
        ConnectionProtocol.bmsMonitoring12 => 0x12,
        ConnectionProtocol.bestway => 0x12,
      };
  String get label => switch (protocol) {
        ConnectionProtocol.jbd => 'JBD',
        ConnectionProtocol.bmsMonitoring10 => 'BMS Monitoring · 0x10',
        ConnectionProtocol.bmsMonitoring12 => 'BMS Monitoring · 0x12',
        ConnectionProtocol.bestway => 'Bestway · BWBM',
      };
  String get modeLabel =>
      preferResponse ? 'cu răspuns GATT' : 'fără răspuns GATT';
  Map<String, Object> toJson() => {
        'protocol': protocol.name,
        'preferResponse': preferResponse,
      };
  static BatteryConnectionOptions? fromJson(Object? value) {
    if (value is! Map) return null;
    final protocol = ConnectionProtocol.values
        .where((p) => p.name == value['protocol'])
        .firstOrNull;
    if (protocol == null || value['preferResponse'] is! bool) return null;
    return BatteryConnectionOptions(protocol,
        preferResponse: value['preferResponse'] as bool);
  }
}
