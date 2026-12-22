import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'connection_test.dart';

/// Separate from battery history: failed tests of an unsaved MAC survive restart.
class ConnectionTestStore {
  final Future<Directory> Function() directory;
  static const maxReports = 20, maxBytes = 512 * 1024;
  Future<void> _writes = Future.value();
  ConnectionTestStore({Future<Directory> Function()? directory})
      : directory = directory ??
            (() async => Directory(
                '${(await getApplicationDocumentsDirectory()).path}/connection-tests'));
  static bool _validId(String value) => RegExp(r'^\d{12,20}$').hasMatch(value);
  static String _name(String id) {
    if (!_validId(id)) throw const FormatException('ID de raport invalid.');
    return 'connection_test_$id.json';
  }

  Future<void> save(ConnectionTestReport report) {
    final name = _name(report.id);
    // Snapshot synchronously, before queueing: later steps cannot change it.
    final contents = report.encode();
    if (utf8.encode(contents).length > maxBytes) {
      return Future.error(StateError('Raportul depășește limita locală.'));
    }
    final write = _writes.then((_) async {
      final root = await directory();
      await root.create(recursive: true);
      final file = File('${root.path}/$name');
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(contents, flush: true);
      await temporary.rename(file.path);
      final files = await _files(root);
      for (final old in files.skip(maxReports)) {
        await old.delete();
      }
    });
    _writes = write.catchError((_) {});
    return write;
  }

  Future<List<File>> _files(Directory root) async {
    if (!await root.exists()) return [];
    final files = await root
        .list(followLinks: false)
        .where((entity) =>
            entity is File &&
            RegExp(r'^connection_test_\d{12,20}\.json$')
                .hasMatch(entity.uri.pathSegments.last))
        .cast<File>()
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  Future<List<ConnectionTestReport>> load() async {
    await _writes;
    final reports = <ConnectionTestReport>[];
    for (final file in (await _files(await directory())).take(maxReports)) {
      try {
        if (await file.length() > maxBytes) continue;
        reports.add(ConnectionTestReport.fromJson(
            Map<String, dynamic>.from(jsonDecode(await file.readAsString()))));
      } catch (_) {/* A damaged file must not hide the other reports. */}
    }
    return reports;
  }
}
