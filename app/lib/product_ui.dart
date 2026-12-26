import 'package:flutter/material.dart';
import 'branding.dart';
import 'palette.dart';
import 'connection_view.dart';

/// A brief outcome in the same place; diagnostics are opened deliberately.
void showUserFailure(BuildContext context, Object error, {String? message}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
      content: Text(message ?? validationMessage(error)),
      action: SnackBarAction(
          label: 'Detalii',
          onPressed: () => showDiagnosticDetails(context, '$error'))));
}

void showSavedMessage(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(message)));
}

/// A quiet, consistent home for related actions.
class ActionGroup extends StatelessWidget {
  final List<Widget> children;
  const ActionGroup({super.key, required this.children});
  @override
  Widget build(BuildContext context) => Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children));
}

class ActionRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback? onTap;
  final bool enabled;
  final String? disabledReason;
  const ActionRow(
      {super.key,
      required this.title,
      this.subtitle,
      required this.icon,
      this.onTap,
      this.enabled = true,
      this.disabledReason});
  @override
  Widget build(BuildContext context) => ListTile(
      minVerticalPadding: 12,
      leading: Icon(icon, size: 22, color: context.tones.muted),
      title: Text(title),
      subtitle: (!enabled && disabledReason != null)
          ? Text(disabledReason!)
          : subtitle == null || subtitle!.isEmpty
              ? null
              : Text(subtitle!),
      trailing:
          onTap == null ? null : const Icon(Icons.chevron_right, size: 20),
      enabled: enabled,
      onTap: enabled ? onTap : null);
}

class EmptyStateCard extends StatelessWidget {
  final IconData icon;
  final String title, message;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyStateCard(
      {super.key,
      required this.icon,
      required this.title,
      required this.message,
      this.actionLabel,
      this.onAction});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(RonicSpace.page),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(icon, size: 28, color: context.tones.muted),
                const SizedBox(height: 12),
                Text(title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(message,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.tones.muted)),
                if (onAction != null && actionLabel != null) ...[
                  const SizedBox(height: 16),
                  OutlinedButton(
                      onPressed: onAction,
                      child: Text(actionLabel!, textAlign: TextAlign.center)),
                ],
              ])));
}

String historyPeriodLabel(int hours) => switch (hours) {
      1 => '1 oră',
      24 => '24 ore',
      168 => '7 zile',
      _ => '30 zile',
    };

Future<int?> chooseHistoryPeriod(BuildContext context, int current) =>
    showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (context) => SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                    RonicSpace.page, 0, RonicSpace.page, 20),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Alege perioada',
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 12),
                      for (final hours in [1, 24, 168, 720])
                        ListTile(
                            title: Text(historyPeriodLabel(hours)),
                            trailing: hours == current
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () => Navigator.pop(context, hours)),
                    ]))));

Future<void> showContextHelp(BuildContext context,
        {required String title, required String text}) =>
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                    RonicSpace.page, 0, RonicSpace.page, 20),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const RonicLogo(width: 80, height: 32),
                      const SizedBox(height: 12),
                      Text(title,
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 12),
                      Text(text),
                      const SizedBox(height: 12),
                      Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Am înțeles'))),
                    ]))));

class ContextHelpButton extends StatelessWidget {
  final String title, text;
  const ContextHelpButton({super.key, required this.title, required this.text});
  @override
  Widget build(BuildContext context) => IconButton(
      tooltip: title,
      onPressed: () => showContextHelp(context, title: title, text: text),
      icon: Icon(Icons.info_outline, size: 20, color: context.tones.muted));
}
