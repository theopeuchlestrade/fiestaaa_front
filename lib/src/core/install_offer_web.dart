import 'dart:js_interop';

import 'package:fiestaaa_front/src/features/beta_pages.dart';
import 'package:material_ui/material_ui.dart';

@JS('fiestaaaInstall')
external _Installer? get _installer;

extension type _Installer(JSObject _) implements JSObject {
  external void record();
  external bool available();
  external void dismiss();
  external JSPromise<JSString> request();
}

void recordInstallAction() => _installer?.record();

List<Widget> installPreferences() => [
  if (_installer?.available() == true) const _InstallTile(),
];

class _InstallTile extends StatefulWidget {
  const _InstallTile();

  @override
  State<_InstallTile> createState() => _InstallTileState();
}

class _InstallTileState extends State<_InstallTile> {
  Future<void> _request() async {
    final installer = _installer;
    if (installer == null) return;
    final result = (await installer.request().toDart).toDart;
    if (!mounted) return;
    if (result != 'hidden') {
      final instructions = switch (result) {
        'ios' => betaText(
          context,
          'Dans Safari, touchez Partager, puis Sur l’écran d’accueil et Ajouter. Si l’option apparaît, activez Ouvrir comme app web.',
          'In Safari, tap Share, then Add to Home Screen and Add. Turn on Open as Web App if offered.',
        ),
        'android' => betaText(
          context,
          'Dans le menu de Chrome, choisissez Ajouter à l’écran d’accueil, puis Installer si cette option est proposée.',
          'In the Chrome menu, choose Add to Home screen, then Install if available.',
        ),
        _ => betaText(
          context,
          'Si votre navigateur le propose, utilisez Installer dans la barre d’adresse ou le menu. Sur Mac, utilisez Ajouter au Dock dans Safari.',
          'If available, choose Install in the address bar or browser menu. On Mac, use Add to Dock in Safari.',
        ),
      };
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(
            betaText(context, 'Installer Fiestaaa', 'Install Fiestaaa'),
          ),
          content: Text(instructions),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(betaText(context, 'Fermer', 'Close')),
            ),
          ],
        ),
      );
      installer.dismiss();
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final installer = _installer;
    if (installer == null || !installer.available()) {
      return const SizedBox.shrink();
    }
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.install_mobile),
      title: Text(betaText(context, 'Installer Fiestaaa', 'Install Fiestaaa')),
      subtitle: Text(
        betaText(
          context,
          'Facultatif. Toutes les fonctions restent accessibles dans votre navigateur.',
          'Optional. You can keep using every feature in your browser.',
        ),
      ),
      onTap: _request,
      trailing: IconButton(
        tooltip: betaText(
          context,
          'Masquer cette suggestion',
          'Hide this suggestion',
        ),
        onPressed: () => setState(() => installer.dismiss()),
        icon: const Icon(Icons.close),
      ),
    );
  }
}
