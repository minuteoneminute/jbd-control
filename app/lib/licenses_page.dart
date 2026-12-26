import 'palette.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'branding.dart';

class RonicLicensesPage extends StatefulWidget {
  final String version;
  const RonicLicensesPage({super.key, required this.version});

  @override
  State<RonicLicensesPage> createState() => _RonicLicensesPageState();
}

class _RonicLicensesPageState extends State<RonicLicensesPage> {
  late final licenses = loadLicenses();

  Future<Map<String, List<LicenseEntry>>> loadLicenses() async {
    final grouped = <String, List<LicenseEntry>>{};
    await for (final entry in LicenseRegistry.licenses) {
      for (final package in entry.packages) {
        grouped.putIfAbsent(package, () => []).add(entry);
      }
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: RonicAppBar(
          textScaler: MediaQuery.textScalerOf(context),
          title: 'Informații legale'),
      body: SafeArea(
          child: FutureBuilder<Map<String, List<LicenseEntry>>>(
              future: licenses,
              builder: (context, state) {
                if (state.hasError) {
                  return const Center(
                      child: Text('Informațiile legale nu pot fi încărcate.'));
                }
                if (!state.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final packages = state.data!.keys.toList()..sort();
                return ListView.builder(
                    itemCount: packages.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return ListTile(
                            title: const Text(appName),
                            subtitle: Text('Versiunea ${widget.version}'));
                      }
                      final package = packages[index - 1];
                      return ListTile(
                          title: Text(package),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                  builder: (_) => Scaffold(
                                      appBar: RonicAppBar(
                                          textScaler:
                                              MediaQuery.textScalerOf(context),
                                          title: package),
                                      body: SafeArea(
                                          child: SingleChildScrollView(
                                              padding: const EdgeInsets.all(
                                                  RonicSpace.page),
                                              child: SelectableText(state
                                                  .data![package]!
                                                  .map((entry) => entry
                                                      .paragraphs
                                                      .map((p) => p.text)
                                                      .join('\n\n'))
                                                  .join('\n\n────────\n\n'))))))));
                    });
              })));
}
