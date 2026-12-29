import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/native_composition_config.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/providers.dart';
import 'card_expander_item.dart';
import 'settings_glass_controls.dart';

/// Inline playback settings form shown on the top-level `/settings/playback`
/// section page.
///
/// The single control is the HDR rendering switch: on requests the macOS
/// native composition host (HDR is output as PQ passthrough), off keeps the
/// Flutter texture renderer (the master-branch SDR path). The choice is
/// resolved once per player session, so it takes effect the next time a video
/// is opened.
class PlaybackSettingsView extends ConsumerStatefulWidget {
  const PlaybackSettingsView({super.key});

  @override
  ConsumerState<PlaybackSettingsView> createState() =>
      _PlaybackSettingsViewState();
}

class _PlaybackSettingsViewState extends ConsumerState<PlaybackSettingsView> {
  /// Mirrors the value the user just picked so the switch reflects the
  /// selection immediately, before the async preference write lands.
  bool? _hdrEnabledDraft;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final manager = ref.watch(playerSettingsManagerProvider);
    final storedMode = NativeCompositionMode.tryParse(
      manager.getNativeCompositionModeRaw(),
    );
    // A previously stored `probe` (from the old three-way picker) still means
    // "native composition requested", so it reads as on; toggling writes the
    // production `auto` mode.
    final effectiveMode = storedMode ?? resolveNativeCompositionBuildMode();
    final enabled =
        _hdrEnabledDraft ?? effectiveMode != NativeCompositionMode.off;

    return GroupedSettingsRows(
      children: [
        CardExpanderItem(
          key: const ValueKey('settings-playback-hdr-row'),
          icon: const Icon(FluentIcons.video),
          heading: Text(l10n.settingsPlaybackHdrTitle),
          caption: Text(l10n.settingsPlaybackHdrCaption),
          trailing: SettingsGlassSwitch(
            key: const ValueKey('settings-playback-hdr-switch'),
            semanticLabel: l10n.settingsPlaybackHdrTitle,
            value: enabled,
            onChanged: (value) {
              setState(() => _hdrEnabledDraft = value);
              unawaited(
                manager.setNativeCompositionMode(
                  (value
                          ? NativeCompositionMode.auto
                          : NativeCompositionMode.off)
                      .value,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
