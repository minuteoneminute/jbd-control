import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jbd_companion/connection_view.dart';
import 'package:jbd_companion/controller.dart';
import 'package:jbd_companion/fleet.dart';
import 'package:jbd_companion/monitoring_pages.dart';
import 'package:jbd_companion/palette.dart';
import 'package:jbd_companion/protocol.dart';
import 'package:jbd_companion/remote_api.dart';
import 'package:jbd_companion/remote_monitor.dart';
import 'package:jbd_companion/remote_page.dart';
import 'package:jbd_companion/service_intervention.dart';
import 'package:jbd_companion/update_card.dart';
import 'package:jbd_companion/updates.dart';
import 'controller_test.dart' show MemoryStore;
import 'monitoring_test.dart' show reading;
import 'readability_ui_test.dart' show capture;

const rawUpdateError = 'Actualizarea nu s-a descărcat: FormatException: '
    'Verificarea SHA-256 a APK-ului a eșuat.';

class UnavailableStore extends MemoryStore {
  @override
  Future<List<BatterySample>> samples(String device,
          {int limit = 3000}) async =>
      throw const FileSystemException('disk full');
  @override
  Future<List<ServiceIntervention>> interventions(String device) async =>
      throw const FileSystemException('disk full');
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Lato')
          ..addFont(rootBundle.load('assets/fonts/Lato-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Lato-Bold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  test(
      'Plain messages keep useful validation and conceal implementation errors',
      () {
    expect(
        validationMessage(
            StateError('Null check operator used on a null value')),
        'Operația nu a putut fi finalizată.');
    expect(validationMessage(const FormatException('Unexpected character')),
        'Operația nu a putut fi finalizată.');
    expect(validationMessage(ArgumentError('Introdu o valoare între 1 și 99.')),
        'Introdu o valoare între 1 și 99.');
    expect(
        activityCaption('Început modificări V12: Capacitate: 100 → 120 (raw)'),
        'Aplicarea modificărilor a început.');
    expect(activityCaption('Scriere incompletă. Recitește configurația.'),
        contains('Unele modificări nu au fost confirmate'));
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
          'Update errors stay readable and technical details require a tap: $brightness $scale',
          (t) async {
        await binding.setSurfaceSize(const Size(320, 568));
        addTearDown(() => binding.setSurfaceSize(null));
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final updater = AppUpdater()..error = rawUpdateError;
        final key = GlobalKey();
        await t.pumpWidget(RepaintBoundary(
            key: key,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: ronicTheme(brightness: brightness),
                home: Scaffold(
                    body: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: UpdateCard(updater: updater))))));
        await t.pumpAndSettle();
        expect(
            find.text(
                'Actualizarea nu a putut fi verificată. Descarcă din nou.'),
            findsOneWidget);
        expect(find.text(rawUpdateError), findsNothing);
        expect(find.textContaining('GitHub'), findsNothing);
        expect(t.takeException(), isNull);
        if (scale == 1) {
          await capture(t, key, 'polish_updates_${brightness.name}');
        }
        final details = find.widgetWithText(TextButton, 'Detalii tehnice');
        await t.ensureVisible(details);
        await t.pumpAndSettle();
        await t.tap(details);
        await t.pumpAndSettle();
        expect(find.text(rawUpdateError), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.tap(find.text('Închide'));
        await t.pumpAndSettle();
        final check = find.text('Verifică acum');
        await t.ensureVisible(check);
        await t.pumpAndSettle();
        final semantics = t.ensureSemantics();
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        semantics.dispose();
        await t.pumpWidget(const SizedBox());
        updater.dispose();
      });
    }

    testWidgets(
        'Remote battery keeps identity in details at 320px and 200% text: $brightness',
        (t) async {
      await binding.setSurfaceSize(const Size(320, 568));
      addTearDown(() => binding.setSurfaceSize(null));
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final battery =
          BmsController(store: MemoryStore(), automaticPolling: false);
      final fleet = FleetController(battery);
      final monitor = RemoteMonitor(fleet)
        ..ready = true
        ..settings = const RemoteSettings(view: true)
        ..lastRead = DateTime.now()
        ..batteries = [
          RemoteBattery.fromJson({
            'gateway': 'test-phone',
            'id': 'AA:BB:CC:DD:EE:FF',
            'name': 'Bateria de acasă',
            'model': 'Test model',
            'connected': true,
            'fresh': true,
            'gatewayOnline': true,
            'receivedAt': DateTime.now().toIso8601String(),
            'sample': reading(DateTime.now()).toJson(),
          })
        ];
      await t.pumpWidget(MaterialApp(
          theme: ronicTheme(brightness: brightness),
          home: RemotePage(monitor: monitor)));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('Bateria de acasă'), 120,
          scrollable: find.byType(Scrollable).first);
      await t.ensureVisible(find.text('Bateria de acasă'));
      await t.pumpAndSettle();
      await t.tap(find.text('Bateria de acasă'));
      await t.pumpAndSettle();
      expect(find.text('AA:BB:CC:DD:EE:FF'), findsNothing);
      expect(find.text('Test model'), findsNothing);
      await t.scrollUntilVisible(find.text('Detalii tehnice'), 160,
          scrollable: find.byType(Scrollable).first);
      await t.ensureVisible(find.text('Detalii tehnice'));
      await t.pumpAndSettle();
      await t.tap(find.text('Detalii tehnice'));
      await t.pumpAndSettle();
      expect(find.text('AA:BB:CC:DD:EE:FF'), findsOneWidget);
      expect(find.text('Test model'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      monitor.dispose();
      fleet.dispose();
      battery.dispose();
    });
  }

  testWidgets(
      'Storage failures use an explanation and retain original diagnostics on request',
      (t) async {
    final battery =
        BmsController(store: UnavailableStore(), automaticPolling: false)
          ..selected = SavedBattery('A', 'Bateria mea');
    for (final page in [
      DailyStatisticsPage(c: battery),
      InterventionsPage(c: battery)
    ]) {
      await t.pumpWidget(MaterialApp(theme: ronicTheme(), home: page));
      await t.pumpAndSettle();
      expect(find.textContaining('FileSystemException'), findsNothing);
      await t.tap(find.text('Detalii tehnice'));
      await t.pumpAndSettle();
      expect(find.textContaining('FileSystemException'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
    battery.dispose();
  });
}
