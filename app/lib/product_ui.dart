import 'package:flutter/material.dart';
import 'branding.dart';
import 'palette.dart';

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
  const ActionRow(
      {super.key,
      required this.title,
      this.subtitle,
      required this.icon,
      this.onTap,
      this.enabled = true});
  @override
  Widget build(BuildContext context) => ListTile(
      minVerticalPadding: 12,
      leading: Icon(icon, size: 22, color: context.tones.muted),
      title: Text(title),
      subtitle: subtitle == null || subtitle!.isEmpty ? null : Text(subtitle!),
      trailing:
          onTap == null ? null : const Icon(Icons.chevron_right, size: 20),
      enabled: enabled,
      onTap: enabled ? onTap : null);
}

Future<void> showContextHelp(BuildContext context,
        {required String title, required String text}) =>
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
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
