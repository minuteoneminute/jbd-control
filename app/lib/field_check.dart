import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

const fieldChecks = [
  (
    'connection',
    'Prima conectare',
    'Conectează bateria prin Bluetooth și verifică dacă apar nivelul, tensiunea și temperaturile.'
  ),
  (
    'qr',
    'Scanarea etichetei QR',
    'Scanează eticheta bateriei. Verifică dacă aplicația alege exact bateria de pe etichetă.'
  ),
  (
    'reconnect',
    'Reconectare rapidă',
    'Deconectează bateria din aplicație și folosește Reconectează. Verifică dacă reapar măsurătorile.'
  ),
  (
    'background',
    'Cu ecranul închis',
    'Activează monitorizarea în fundal. Închide ecranul două minute, apoi revino și verifică dacă datele sunt recente.'
  ),
  (
    'signal',
    'Pierderea semnalului',
    'Îndepărtează telefonul până se pierde conexiunea, apoi revino lângă baterie. Verifică mesajul afișat și reconectarea.'
  ),
  (
    'notification',
    'Notificări și deschiderea alertei',
    'Din Alerte, trimite notificarea de test. Atinge notificarea și verifică dacă se deschide bateria corectă.'
  ),
  (
    'heating',
    'Indicatorul de încălzire',
    'Pentru o baterie cu încălzire, verifică indicatorul când încălzirea funcționează în utilizarea obișnuită. Pentru o baterie fără încălzire, verifică dacă indicatorul lipsește. Dacă nu poți verifica acum, lasă În așteptare.'
  ),
  (
    'legacy',
    'Modelul vechi',
    'Pe modelul vechi, verifică valorile citite și exportă și Test conectare baterie din Asistență. Pentru alt model, alege Nu se aplică.'
  ),
];
const fieldResults = {
  'pending': 'În așteptare',
  'passed': 'Funcționează',
  'failed': 'Problemă observată',
  'notApplicable': 'Nu se aplică'
};

class FieldCheckStore {
  static const key = 'ronic_field_checks_v1';
  final bool persistent;
  FieldCheckStore({this.persistent = true});
  List<Map<String, dynamic>> _memory = [];
  Future<List<Map<String, dynamic>>> load() async {
    final text = persistent
        ? (await SharedPreferences.getInstance()).getString(key)
        : null;
    if (!persistent) {
      return _memory.map((r) => Map<String, dynamic>.from(r)).toList();
    }
    if (text == null) return [];
    final values = jsonDecode(text);
    if (values is! List) {
      throw const FormatException('Verificări salvate invalide.');
    }
    return values
        .whereType<Map>()
        .where((r) =>
            r['schemaVersion'] == 1 &&
            r['id'] is String &&
            RegExp(r'^\d{1,20}$').hasMatch(r['id']) &&
            r['device'] is String &&
            r['results'] is Map &&
            r['observations'] is List)
        .take(20)
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
  }

  Future<void> save(Map<String, dynamic> session) async {
    final copy = jsonDecode(jsonEncode(session)) as Map<String, dynamic>;
    final values = await load();
    values.removeWhere((r) => r['id'] == copy['id']);
    values.insert(0, copy);
    final kept = values.take(20).toList();
    if (persistent) {
      final saved = await (await SharedPreferences.getInstance())
          .setString(key, jsonEncode(kept));
      if (!saved) throw StateError('Verificarea nu a putut fi salvată.');
    } else {
      _memory = kept;
    }
  }
}
