import 'package:flutter/material.dart';
import 'branding.dart';
import 'controller.dart';
import 'product_ui.dart';
import 'widgets.dart';

String backgroundMonitoringStatus(BmsController c) => !c.background
    ? 'Oprită'
    : c.connected
        ? 'Activată'
        : 'Activată · așteaptă conectarea';

class BackgroundMonitoringLink extends StatelessWidget {
  final BmsController c;
  const BackgroundMonitoringLink({super.key, required this.c});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: c,
      builder: (context, _) => ActionRow(
          key: const Key('background-monitoring-settings'),
          title: 'Monitorizare în fundal',
          subtitle: backgroundMonitoringStatus(c),
          icon: Icons.phonelink_ring_outlined,
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            Navigator.push<void>(
                context,
                MaterialPageRoute(
                    builder: (_) => BackgroundMonitoringPage(c: c)));
          }));
}

class BackgroundMonitoringPage extends StatefulWidget {
  final BmsController c;
  const BackgroundMonitoringPage({super.key, required this.c});
  @override
  State<BackgroundMonitoringPage> createState() =>
      _BackgroundMonitoringPageState();
}

class _BackgroundMonitoringPageState extends State<BackgroundMonitoringPage> {
  bool saving = false;
  Future<void> change(bool value) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await widget.c.preferences(keepBackground: value);
      if (mounted && widget.c.background != value) {
        showUserFailure(
            context,
            StateError(widget.c.error.isEmpty
                ? 'Monitorizarea nu a putut fi activată.'
                : widget.c.error),
            message: 'Monitorizarea în fundal nu a pornit. Reîncearcă.');
      }
    } catch (e) {
      if (mounted) {
        showUserFailure(context, e,
            message: 'Setarea nu a putut fi schimbată. Reîncearcă.');
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: widget.c,
      builder: (context, _) {
        final c = widget.c;
        return Scaffold(
            appBar: RonicAppBar(
                title: 'Monitorizare în fundal',
                textScaler: MediaQuery.textScalerOf(context)),
            body: SafeArea(
                top: false,
                child: ListView(
                    padding: const EdgeInsets.all(RonicSpace.page),
                    children: [
                      const Text(
                          'Activează pentru citiri și alerte cu ecranul închis. Conexiunea Bluetooth cu bateria trebuie să rămână activă.'),
                      const SizedBox(height: RonicSpace.content),
                      ActionGroup(children: [
                        SwitchListTile(
                            key: const Key('background-monitoring-toggle'),
                            title:
                                const Text('Permite monitorizarea în fundal'),
                            subtitle: Text(saving
                                ? 'Se aplică…'
                                : backgroundMonitoringStatus(c)),
                            value: c.background,
                            onChanged: saving ? null : change),
                      ]),
                      if (c.background && !c.connected)
                        const Padding(
                            padding: EdgeInsets.symmetric(
                                vertical: RonicSpace.content),
                            child: Text(
                                'Setarea va fi folosită când conectezi bateria.')),
                      if (c.isolated || c.demo)
                        const Padding(
                            padding: EdgeInsets.symmetric(
                                vertical: RonicSpace.content),
                            child: Text(
                                'Mod demo · setare temporară, fără monitorizarea unei baterii reale.')),
                      const SizedBox(height: RonicSpace.content),
                      const Text(
                          'Dacă închizi complet aplicația sau pierzi conexiunea, monitorizarea se întrerupe.'),
                    ])));
      });
}
