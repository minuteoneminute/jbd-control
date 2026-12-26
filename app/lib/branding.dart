import 'package:flutter/material.dart';
import 'dart:math';
import 'palette.dart';

const appName = 'Ronic Smart Manager';
const appTagline = 'Energia ta, sub control.';
const appDescription =
    'Descoperă o experiență simplă de monitorizare a energiei. '
    'Conectează bateria și controlerul solar, urmărește fluxurile de energie '
    'și vezi starea sistemului tău dintr-o privire. '
    'Accesează detaliile bateriei, temperaturile și istoricul atunci când ai nevoie. '
    'Acasă, în autorulotă sau în sistemul tău independent, Ronic Smart Manager '
    'aduce informațiile esențiale într-un singur loc.';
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
  @override
  Size get preferredSize => Size.fromHeight(max(60, textScaler.scale(16) + 24));
  @override
  Widget build(BuildContext context) {
    final showBrand = leading == null && !Navigator.canPop(context);
    return AppBar(
        toolbarHeight: preferredSize.height,
        titleSpacing: showBrand ? 16 : 0,
        leading: leading,
        automaticallyImplyLeading: automaticallyImplyLeading,
        title: Row(children: [
          RonicLogo(width: showBrand ? 80 : 56, height: 32),
          Container(
              width: 1,
              height: 22,
              margin: EdgeInsets.symmetric(horizontal: showBrand ? 12 : 8),
              color: context.tones.outline.withOpacity(.4)),
          Expanded(
              child: Text(title == appName ? 'Smart Manager' : title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: RonicType.section,
                      fontWeight: FontWeight.w700))),
        ]),
        actions: actions);
  }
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
                    fontSize: RonicType.section, fontWeight: FontWeight.w700))),
        if (trailing != null) trailing!,
      ]);
}
