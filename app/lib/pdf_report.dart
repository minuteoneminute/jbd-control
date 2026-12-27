import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'branding.dart';
import 'daily_statistics.dart';
import 'parameters.dart';
import 'protocol.dart';
import 'reading_schedule.dart';
import 'service_intervention.dart';

class BatteryPdfReport {
  final String device, name, model, version;
  final BatterySample sample;
  final bool connected, demo;
  final List<DailyStatistics> days;
  final List<ServiceIntervention> interventions;
  BatteryPdfReport(
      {required this.device,
      required this.name,
      required this.model,
      required this.version,
      required this.sample,
      required this.connected,
      required this.demo,
      this.days = const [],
      this.interventions = const []});

  Future<Uint8List> generate({DateTime? generatedAt}) async {
    final regular =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Lato-Regular.ttf'));
    final bold =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Lato-Bold.ttf'));
    final logo = pw.MemoryImage(
        (await rootBundle.load('assets/ronic-logo.png')).buffer.asUint8List());
    final generated = generatedAt ?? DateTime.now();
    final pdf = pw.Document(
        title: 'Raport baterie RONIC · $name',
        author: appName,
        creator: '$appName $version');
    String time(DateTime t) =>
        t.toLocal().toIso8601String().replaceFirst('T', ' ');
    pw.Widget title(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 18, bottom: 8),
        child: pw.Text(text, style: pw.TextStyle(font: bold, fontSize: 14)));
    pw.Widget table(List<String> headers, List<List<String>> rows) =>
        pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(font: bold),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellStyle: pw.TextStyle(font: regular, fontSize: 9),
            cellPadding: const pw.EdgeInsets.all(6));
    pdf.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        maxPages: 100,
        margin: const pw.EdgeInsets.all(36),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        header: (_) => pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Container(
                      color: PdfColors.grey900,
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Image(logo,
                          width: 110, height: 42, fit: pw.BoxFit.contain)),
                  pw.Text('Raport baterie${demo ? " · DEMO" : ""}',
                      style: pw.TextStyle(font: bold, fontSize: 18)),
                ]),
        footer: (context) => pw.Padding(
            padding: const pw.EdgeInsets.only(top: 12),
            child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('$appName $version',
                      style: const pw.TextStyle(fontSize: 8)),
                  pw.Text('${context.pageNumber}/${context.pagesCount}',
                      style: const pw.TextStyle(fontSize: 8))
                ])),
        build: (_) => [
              title(name),
              pw.Text(
                  'Generat: ${time(generated)}\nUltima măsurătoare: ${time(sample.time)}\nID Bluetooth: $device\nModel: ${model.isEmpty ? "necomunicat" : model}\nFirmware: ${sample.firmware}\nData fabricației raportată: ${sample.production}'),
              pw.SizedBox(height: 10),
              pw.Text(demo
                  ? 'DATE SIMULATE. Acest document nu descrie o baterie reală.'
                  : !connected ||
                          generated.difference(sample.time).abs() >
                              ReadingSchedule.historyMaxGap
                      ? 'Date istorice: bateria este deconectată sau citirea nu mai este recentă.'
                      : 'Instantaneu al ultimei citiri. Starea bateriei se poate schimba după această dată.'),
              title('Starea raportată de BMS'),
              table([
                'Mărime',
                'Valoare'
              ], [
                ['Tensiune', '${sample.voltage.toStringAsFixed(2)} V'],
                [
                  'Curent (+ încărcare)',
                  '${sample.current.toStringAsFixed(2)} A'
                ],
                ['Putere', '${sample.power.toStringAsFixed(1)} W'],
                ['Nivel încărcare', '${sample.soc}%'],
                [
                  sample.sourceProtocol == 'bestway'
                      ? 'Capacitate rămasă / configurată BMS'
                      : 'Capacitate rămasă / nominală raportată',
                  '${sample.remaining.toStringAsFixed(2)} / ${sample.capacity.toStringAsFixed(2)} Ah'
                ],
                ['Cicluri raportate', '${sample.cycles}'],
                if (sample.mosTemperatures.isNotEmpty)
                  [
                    'Temperaturi MOS',
                    sample.mosTemperatures
                        .map((t) => '${t.toStringAsFixed(1)} °C')
                        .join(' / ')
                  ],
                [
                  'MOS încărcare / descărcare',
                  '${sample.chargingEnabled ? "pornit" : "oprit"} / ${sample.dischargingEnabled ? "pornit" : "oprit"}'
                ],
              ]),
              pw.SizedBox(height: 8),
              pw.Text(
                  'Capacitatea nominală este o valoare configurată/raportată de BMS, nu o măsurare a sănătății bateriei.',
                  style: const pw.TextStyle(fontSize: 9)),
              title('Protecții active'),
              pw.Text(sample.alarms.isEmpty
                  ? 'Nicio protecție activă în ultima citire.'
                  : sample.alarms.join('\n')),
              title('Celule'),
              if (sample.cells.isEmpty)
                pw.Text('Valorile celulelor nu sunt disponibile.')
              else
                table([
                  'Celulă',
                  'Tensiune (V)',
                  'Balansare'
                ], [
                  for (var i = 0; i < sample.cells.length; i++)
                    [
                      '${i + 1}',
                      sample.cells[i].toStringAsFixed(3),
                      sample.sourceProtocol != 'jbd'
                          ? 'neraportată'
                          : sample.balance & (1 << i) != 0
                              ? 'activă'
                              : 'inactivă'
                    ]
                ]),
              title('Temperaturi'),
              if (sample.temperatures.isEmpty)
                pw.Text('Nu sunt raportate sonde.')
              else
                table([
                  'Sondă',
                  'Temperatură (°C)'
                ], [
                  for (var i = 0; i < sample.temperatures.length; i++)
                    ['${i + 1}', sample.temperatures[i].toStringAsFixed(1)]
                ]),
              if (days.isNotEmpty) ...[
                title('Statistici zilnice · ultimele 7 zile cu date'),
                table([
                  'Zi',
                  'Încărcare Wh',
                  'Descărcare Wh',
                  'Ore acoperite'
                ], [
                  for (final d in days.take(7))
                    [
                      '${d.day.year}-${d.day.month}-${d.day.day}',
                      d.chargeWh.toStringAsFixed(1),
                      d.dischargeWh.toStringAsFixed(1),
                      (d.coveredSeconds / 3600).toStringAsFixed(2)
                    ]
                ]),
                pw.Text(
                    'Estimări între citiri la maximum ${ReadingSchedule.historyMaxGap.inSeconds} s distanță. Pauzele mai lungi sunt excluse. Aceste valori nu înlocuiesc un contor de energie.',
                    style: const pw.TextStyle(fontSize: 9)),
              ],
              title('Intervenții Service înregistrate în aplicație'),
              if (interventions.isEmpty)
                pw.Text('Nicio intervenție înregistrată.')
              else ...[
                pw.Text(
                    'Ultimele ${interventions.take(10).length} intervenții. Fișele JSON conțin înregistrarea completă.'),
                for (final r in interventions.take(10)) ...[
                  title('${time(r.started)} · ${r.reason}'),
                  pw.Text(
                      'Stare: ${r.statusLabel}\n${r.result.isEmpty ? "Fără confirmare finală. Recitește configurația." : r.result}'),
                  if (r.restoredSnapshotTime != null)
                    pw.Text(
                        'Copie restaurată #${r.restoredSnapshotId}: ${time(r.restoredSnapshotTime!)}'),
                  table([
                    'Parametru',
                    'Înainte',
                    'Cerut',
                    'Recitit'
                  ], [
                    for (final p in parameters
                        .where((p) => r.before[p.id] != r.requested[p.id]))
                      [
                        p.label,
                        r.formatWord(p.id, r.before[p.id]),
                        r.formatWord(p.id, r.requested[p.id]),
                        r.formatWord(p.id, r.actual?[p.id])
                      ]
                  ]),
                ],
              ],
            ]));
    return pdf.save();
  }
}
