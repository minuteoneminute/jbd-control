import 'package:flutter/material.dart';
import 'connection_view.dart' show friendlyBmsError;
import 'palette.dart';
import 'branding.dart';
import 'connection_help.dart';

class AppProblem {
  final String source, detail, summary;
  final bool warning, dismissible, connection;
  const AppProblem(
      {required this.source,
      required this.detail,
      required this.summary,
      this.warning = false,
      this.dismissible = false,
      this.connection = false});

  // The same controller error and caught exception share one identity.
  String get identity => '$source:${detail.trim()}';
  factory AppProblem.operation(String detail,
          {required String source, bool connected = true}) =>
      AppProblem(
          source: source,
          detail: detail,
          summary: friendlyBmsError(detail, connected: connected),
          dismissible: true);
}

class AppFeedback extends ChangeNotifier {
  AppProblem? _operation;
  final _dismissed = <String>{};
  List<AppProblem> _candidates = const [];
  void report(AppProblem problem) {
    _operation = problem;
    _dismissed
        .removeWhere((identity) => identity.startsWith('${problem.source}:'));
    notifyListeners();
  }

  void clearOperation() {
    if (_operation == null) return;
    _operation = null;
    notifyListeners();
  }

  List<AppProblem> visible(Iterable<AppProblem> passive) {
    _candidates = [if (_operation != null) _operation!, ...passive];
    final identities = _candidates.map((p) => p.identity).toSet();
    _dismissed.retainWhere(identities.contains);
    final bySource = <String, AppProblem>{};
    for (final p in _candidates) {
      if (!_dismissed.contains(p.identity)) {
        bySource.putIfAbsent(p.source, () => p);
      }
    }
    return bySource.values.toList();
  }

  void dismiss(AppProblem problem) {
    if (!problem.dismissible) return;
    _dismissed.addAll([
      problem.identity,
      for (final candidate in _candidates)
        if (candidate.source == problem.source) candidate.identity,
    ]);
    if (_operation?.identity == problem.identity) _operation = null;
    notifyListeners();
  }
}

class AppFeedbackScope extends InheritedNotifier<AppFeedback> {
  const AppFeedbackScope(
      {super.key, required AppFeedback feedback, required super.child})
      : super(notifier: feedback);
  static AppFeedback? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppFeedbackScope>()?.notifier;
}

Future<void> showAppProblems(BuildContext context, List<AppProblem> problems) =>
    showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
                title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const RonicLogo(width: 72, height: 28),
                      const SizedBox(height: 12),
                      Text(
                          problems.length > 1 ? 'Alerte și mesaje' : 'Detalii'),
                    ]),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (final problem in problems)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(problem.summary),
                              if (problem.detail != problem.summary)
                                ExpansionTile(
                                    title: const Text('Detalii tehnice'),
                                    children: [SelectableText(problem.detail)]),
                            ])),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Închide')),
                ]));

/// All problems have one presentation area. Raw diagnostics require an
/// explicit second disclosure and never appear in a transient error snackbar.
class AttentionPanel extends StatelessWidget {
  final List<AppProblem> problems;
  final VoidCallback? onDismiss;
  final Future<void> Function()? retry;
  final String retryLabel;
  final bool deviceSettingsEnabled;
  const AttentionPanel(
      {super.key,
      required this.problems,
      this.onDismiss,
      this.retry,
      this.deviceSettingsEnabled = false,
      this.retryLabel = 'Reîncearcă'});

  @override
  Widget build(BuildContext context) {
    if (problems.isEmpty) return const SizedBox.shrink();
    final first = problems.first;
    final color = first.warning ? context.tones.warning : context.tones.error;
    return Semantics(
        container: true,
        liveRegion: true,
        child: Container(
            key: const Key('app-attention'),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 0),
            decoration: BoxDecoration(
                color: color.withOpacity(.08),
                borderRadius: BorderRadius.circular(RonicShape.control)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.warning_amber_rounded,
                        size: 18, color: color)),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(first.summary,
                        style:
                            TextStyle(fontSize: RonicType.body, color: color))),
              ]),
              if (problems.length > 1)
                Padding(
                    padding: const EdgeInsets.only(top: 4, left: 26),
                    child: Text('${problems.length} mesaje de verificat',
                        style: TextStyle(
                            fontSize: RonicType.caption,
                            color: context.tones.muted))),
              Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (retry != null && first.connection)
                      TextButton.icon(
                          onPressed: retry,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(retryLabel)),
                    if (first.connection)
                      TextButton(
                          onPressed: () => showConnectionHelp(context,
                              detail: first.detail,
                              retry: retry,
                              deviceSettingsEnabled: deviceSettingsEnabled),
                          child: const Text('Ajutor conectare')),
                    TextButton(
                        onPressed: () => showAppProblems(context, problems),
                        child: Text(first.warning ? 'Vezi alerta' : 'Detalii')),
                    if (first.dismissible && onDismiss != null)
                      IconButton(
                          tooltip: 'Închide mesajul',
                          onPressed: onDismiss,
                          icon: const Icon(Icons.close, size: 18)),
                  ]),
            ])));
  }
}
