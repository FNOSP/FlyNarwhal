import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/config/native_composition_config.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../../../providers/providers.dart';
import 'card_expander_item.dart';
import 'settings_glass_controls.dart';

/// Inline playback settings form shown on the top-level `/settings/playback`
/// section page.
///
/// The default group holds the video debug switch, which turns on the player
/// top-bar debug button that opens the live stats overlay. Below it, a
/// separate experimental group holds the HDR rendering switch: on requests
/// the macOS native composition host (HDR is output as PQ passthrough), off
/// keeps the Flutter texture renderer (the master-branch SDR path). The HDR
/// choice is resolved once per player session, so it takes effect the next
/// time a video is opened. Linux has no HDR pipeline yet, so the whole
/// experimental group is hidden there.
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
    final settings = ref.watch(settingsProvider);
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final storedMode = NativeCompositionMode.tryParse(
      manager.getNativeCompositionModeRaw(),
    );
    // A previously stored `probe` (from the old three-way picker) still means
    // "native composition requested", so it reads as on; toggling writes the
    // production `auto` mode.
    final effectiveMode = storedMode ?? resolveNativeCompositionBuildMode();
    final enabled =
        _hdrEnabledDraft ?? effectiveMode != NativeCompositionMode.off;
    // Linux has no HDR pipeline yet: hide the HDR row and its group title.
    final showExperimentalGroup = defaultTargetPlatform != TargetPlatform.linux;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupedSettingsRows(
          children: [
            CardExpanderItem(
              key: const ValueKey('settings-playback-video-debug-row'),
              icon: const Icon(FluentIcons.bug),
              heading: Text(l10n.settingsGeneralVideoDebug),
              caption: Text(l10n.settingsGeneralVideoDebugCaption),
              trailing: SettingsGlassSwitch(
                key: const ValueKey('settings-playback-video-debug-switch'),
                semanticLabel: l10n.settingsGeneralVideoDebug,
                value: settings.videoDebugEnabled,
                onChanged: settingsNotifier.setVideoDebugEnabled,
              ),
            ),
          ],
        ),
        if (showExperimentalGroup)
          GroupedSettingsRows(
            title: l10n.settingsGroupExperimental,
            children: [
              CardExpanderItem(
                key: const ValueKey('settings-playback-hdr-row'),
                icon: Builder(
                  builder: (context) {
                    final iconColor = IconTheme.of(context).color;
                    // Draw the glyph larger to match sibling 16px Fluent
                    // glyphs that read as ~20px visual boxes, while keeping
                    // the 16px layout footprint so the title column does not
                    // shift right.
                    return SizedBox(
                      width: 16,
                      height: 16,
                      child: OverflowBox(
                        maxWidth: 20,
                        maxHeight: 20,
                        child: SvgPicture.asset(
                          'assets/icons/fluent/hdr.svg',
                          width: 20,
                          height: 20,
                          colorFilter: iconColor == null
                              ? null
                              : ColorFilter.mode(iconColor, BlendMode.srcIn),
                        ),
                      ),
                    );
                  },
                ),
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
          ),
      ],
    );
  }
}
