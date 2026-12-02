// „Über Areole“: Version, Datenschutzerklärung, Impressum und Lizenzen.
//
// Befehl `help.about` im Menü Datei (Gruppe „Hilfe“, auch in der Palette).
// Lizenzen über Flutters `showLicensePage`; die Pakete liefert Flutter selbst
// (NOTICES), gebündelte Assets ohne Paket (Schrift Inter) registriert
// [registerBundledLicenses] über `LicenseRegistry`.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:url_launcher/url_launcher.dart';

import '../../design/areole_theme.dart';
import '../../design/brand_mark.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'app_version.dart';

/// Öffentliche Adressen (Store-Eintrag, Website, App nutzen dieselben).
abstract final class AreoleLinks {
  static const website = 'https://areole.intsode.com/';
  static const privacy = 'https://areole.intsode.com/datenschutz/';
  static const privacyEn = 'https://areole.intsode.com/privacy/';
  static const imprint = 'https://intsode.com/ueber-uns/';
  static const mail = 'info@intsode.com';
}

/// Gebündelte Assets mit eigener Lizenz, die Flutters NOTICES nicht enthält:
/// Inter (eigenes Asset) und die Symbolschrift Material Icons aus dem
/// Flutter-SDK (`bin/cache/artifacts/material_fonts/materialicons_license.txt`).
const bundledLicenses = [
  (package: 'Inter (Schrift)', asset: 'assets/fonts/OFL-Inter.txt'),
  (
    package: 'Material Icons (Schrift)',
    asset: 'assets/licenses/material_icons_LICENSE.txt',
  ),
];

var _licensesRegistered = false;

/// Registriert die Lizenzen der gebündelten Assets einmalig.
void registerBundledLicenses({AssetBundle? bundle}) {
  if (_licensesRegistered) return;
  _licensesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    for (final l in bundledLicenses) {
      final text = await (bundle ?? rootBundle).loadString(l.asset);
      yield LicenseEntryWithLineBreaks([l.package], text);
    }
  });
}

void registerAboutFeature(Workspace ws) {
  registerBundledLicenses();
  ws.commands.register(
    AreoleCommand(
      id: 'help.about',
      label: 'Über Areole …',
      menu: CommandMenu.file,
      icon: Icons.info_outline_rounded,
      group: 'Hilfe',
      order: 900,
      scope: CommandScope.global,
      keywords: 'version info lizenzen datenschutz impressum hilfe',
      run: (c) => showAboutAreole(c.context),
    ),
  );
}

/// Öffnet [url] außerhalb der App (Browser). Android braucht dafür keine
/// Internet-Berechtigung, das erledigt der Browser.
Future<bool> Function(Uri uri) openExternalUrl = (uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

Future<void> showAboutAreole(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => const AboutAreoleDialog(),
  );
}

class AboutAreoleDialog extends StatelessWidget {
  const AboutAreoleDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = Theme.of(context).textTheme;

    Widget link(String key, IconData icon, String label, String url) => ListTile(
      key: Key('about-$key'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, size: 20, color: p.accent),
      title: Text(label),
      trailing: Icon(Icons.open_in_new_rounded, size: 16, color: p.textMuted),
      onTap: () => openExternalUrl(Uri.parse(url)),
    );

    return AlertDialog(
      key: const Key('about-dialog'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const AreoleMark(size: 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Areole', style: t.headlineSmall),
                        Text(
                          'Version $kAreoleVersion (Build $kAreoleBuild)',
                          key: const Key('about-version'),
                          style: t.bodyMedium?.copyWith(color: p.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Mindmaps im .mmap-Format öffnen, bearbeiten und speichern – '
                'ohne Konto, ohne Server, ohne Werbung. Deine Maps bleiben auf '
                'deinem Gerät.',
                style: t.bodyMedium,
              ),
              const SizedBox(height: 8),
              Text(
                '© 2026 Göran Hegenberg · INTSODE',
                style: t.bodySmall?.copyWith(color: p.textMuted),
              ),
              const SizedBox(height: 8),
              link('privacy', Icons.shield_outlined, 'Datenschutzerklärung',
                  AreoleLinks.privacy),
              link('imprint', Icons.business_outlined, 'Impressum',
                  AreoleLinks.imprint),
              link('website', Icons.public_rounded, 'areole.intsode.com',
                  AreoleLinks.website),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('about-licenses'),
          onPressed: () => showLicensePage(
            context: context,
            applicationName: 'Areole',
            applicationVersion: '$kAreoleVersion ($kAreoleBuild)',
            applicationIcon: const Padding(
              padding: EdgeInsets.all(12),
              child: AreoleMark(size: 48),
            ),
            applicationLegalese: '© 2026 Göran Hegenberg · INTSODE',
          ),
          child: const Text('Lizenzen'),
        ),
        FilledButton(
          key: const Key('about-close'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Schließen'),
        ),
      ],
    );
  }
}

/// Für Tests: Registrierung zurücksetzen.
@visibleForTesting
void resetBundledLicensesForTest() => _licensesRegistered = false;
