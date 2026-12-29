import 'package:fluent_ui/fluent_ui.dart';

import '../../l10n/generated/app_localizations.dart';

/// Deep-link targets inside the settings page.
///
/// Callers address one with the `section` query parameter, e.g.
/// `context.go('/settings?section=server')`. To expose a new target, add a
/// value here and attach its key (`_sectionKeys[value]`) to the matching
/// section header in the settings page.
enum SettingsSection {
  account,
  general,
  appearance,
  playback,
  server,
  privacy,
  about;

  String get path => '/settings/$name';

  String label(AppLocalizations l10n) => switch (this) {
    account => l10n.settingsSectionAccount,
    appearance => l10n.settingsSectionAppearance,
    general => l10n.settingsSectionGeneral,
    playback => l10n.settingsPlaybackTitle,
    server => l10n.settingsSectionServer,
    privacy => l10n.settingsSectionPrivacy,
    about => l10n.settingsSectionAbout,
  };

  IconData get icon => switch (this) {
    account => FluentIcons.contact,
    appearance => FluentIcons.color,
    general => FluentIcons.settings,
    playback => FluentIcons.play,
    server => FluentIcons.server,
    privacy => FluentIcons.lock,
    about => FluentIcons.info,
  };

  static SettingsSection? fromUri(Uri uri) {
    final segments = uri.pathSegments;
    if (segments.isEmpty || segments.first != 'settings') return null;
    return tryParse(
          segments.length > 1 ? segments[1] : uri.queryParameters['section'],
        ) ??
        account;
  }

  /// Parses the `section` query parameter. Unknown or missing values return
  /// null, meaning "no jump".
  static SettingsSection? tryParse(String? value) {
    if (value == null) return null;
    for (final section in values) {
      if (section.name == value) return section;
    }
    return null;
  }
}
