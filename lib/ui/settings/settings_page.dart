import '../../l10n/generated/app_localizations.dart';
import 'settings_section.dart';

enum SettingsPage {
  shortcuts(SettingsSection.general, 'shortcuts'),
  smartSkip(SettingsSection.server, 'smart-skip'),
  dandanplay(SettingsSection.server, 'dandanplay'),
  fallbackServers(SettingsSection.server, 'fallback-servers'),
  thumbnailScan(SettingsSection.server, 'thumbnail-scan'),
  gpu(SettingsSection.server, 'gpu'),
  certificates(SettingsSection.privacy, 'ssl-certificates'),
  changelog(SettingsSection.about, 'changelog'),
  cron(SettingsSection.server, 'cron', parent: thumbnailScan),
  directories(SettingsSection.server, 'directories', parent: thumbnailScan),
  failures(SettingsSection.server, 'failures', parent: thumbnailScan),
  editServer(SettingsSection.server, 'edit', parent: fallbackServers);

  const SettingsPage(this.section, this.segment, {this.parent});

  final SettingsSection section;
  final String segment;
  final SettingsPage? parent;

  String get parentPath => parent?.path ?? section.path;
  String get path => '$parentPath/$segment';

  String label(AppLocalizations l10n) => switch (this) {
    shortcuts => l10n.shortcutsTitle,
    smartSkip => l10n.smartSkipConfigTitle,
    dandanplay => l10n.danmuDandanDialogTitle,
    fallbackServers => l10n.danmuSourceFallbackDialogTitle,
    thumbnailScan => l10n.thumbnailScanDialogTitle,
    gpu => l10n.settingsGpuDecodeTitle,
    certificates => l10n.sslTrustedTitle,
    changelog => l10n.settingsAboutChangelog,
    cron => l10n.cronGeneratorTitle,
    directories => l10n.nasDirPickerTitle,
    failures => l10n.thumbnailScanFailuresDialogTitle,
    editServer => l10n.danmuSourceFallbackEdit,
  };
}
