// Logo dell'applicazione (W4U – WFM for Utilities).
// Le immagini sono generate da tools/branding/genera_icone.py a partire da
// assets/images/Logo W4U.png.

import 'package:flutter/material.dart';

/// Logo completo (emblema + scritta), su fondo bianco.
const String kAppLogoAsset = 'assets/images/logo_w4u.png';

/// Solo l'emblema quadrato blu, con angoli trasparenti.
const String kAppLogoIconAsset = 'assets/images/logo_w4u_icon.png';

/// Logo completo dentro una card bianca arrotondata: la scritta è blu scuro,
/// quindi sugli sfondi blu (accesso, splash) serve un fondo chiaro.
class AppLogoCard extends StatelessWidget {
  const AppLogoCard({super.key, this.width = 280});

  /// Larghezza desiderata del logo (si riduce se lo spazio non basta).
  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 28,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Image.asset(kAppLogoAsset, width: width, fit: BoxFit.contain),
    );
  }
}
