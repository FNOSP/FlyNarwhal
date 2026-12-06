/// Deep-link targets inside the settings page.
///
/// Callers address one with the `section` query parameter, e.g.
/// `context.go('/settings?section=server')`. To expose a new target, add a
/// value here and attach its key (`_sectionKeys[value]`) to the matching
/// section header in the settings page.
enum SettingsSection {
  account,
  appearance,
  general,
  server,
  privacy,
  about;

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
