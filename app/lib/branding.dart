import 'package:flutter/material.dart';
import 'dart:math';
import 'palette.dart';

const appName = 'Ronic Battery Manager';
const ronicLogoAsset = 'assets/ronic-logo.png';

class RonicLogo extends StatelessWidget {
  final double width, height;
  const RonicLogo({super.key, this.width = 144, this.height = 48});

  @override
  Widget build(BuildContext context) => Image.asset(ronicLogoAsset,
      width: width,
      height: height,
      fit: BoxFit.contain,
      alignment: Alignment.centerLeft,
      semanticLabel: 'Sigla RONIC');
}

class RonicAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final Widget? leading;
  final List<Widget>? actions;
  final bool automaticallyImplyLeading;
  final TextScaler textScaler;
  const RonicAppBar(
      {super.key,
      required this.title,
      this.leading,
      this.actions,
      this.textScaler = TextScaler.noScaling,
      this.automaticallyImplyLeading = true});

  double get titleHeight => max(32, textScaler.scale(22) + 8);
  @override
  Size get preferredSize => Size.fromHeight(64 + titleHeight);

  @override
  Widget build(BuildContext context) => AppBar(
      toolbarHeight: 64,
      titleSpacing: 16,
      title: const RonicLogo(),
      leading: leading,
      automaticallyImplyLeading: automaticallyImplyLeading,
      actions: actions,
      bottom: PreferredSize(
          preferredSize: Size.fromHeight(titleHeight),
          child: Container(
              height: titleHeight,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(children: [
                Container(
                    width: 3,
                    height: 18,
                    margin: const EdgeInsets.only(right: 10),
                    decoration: BoxDecoration(
                        color: ronicOrange,
                        borderRadius: BorderRadius.circular(2))),
                Expanded(
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w600))),
              ]))));
}

class RonicMenuHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const RonicMenuHeader({super.key, required this.title, this.trailing});

  @override
  Widget build(BuildContext context) => Row(children: [
        const RonicLogo(width: 100, height: 40),
        const SizedBox(width: 16),
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w600))),
        if (trailing != null) trailing!,
      ]);
}
