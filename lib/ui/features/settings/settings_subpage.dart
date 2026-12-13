import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/fly_narwhal_client_code.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/fly_narwhal_client_auth.dart';
import '../../../providers/fly_narwhal_server_capabilities.dart';
import '../../../providers/providers.dart';
import '../../settings/settings_page.dart';
import '../../settings/settings_section.dart';
import 'widgets/scan_directories_page.dart';
import 'widgets/card_expander_item.dart';
import 'widgets/changelog_dialog.dart';
import 'widgets/cron/cron_generator_dialog.dart';
import 'widgets/danmu_dandan_source_dialog.dart';
import 'widgets/danmu_fallback_servers_dialog.dart';
import 'widgets/gpu_decode_config_dialog.dart';
import 'widgets/settings_glass_controls.dart';
import 'widgets/shortcut_settings_dialog.dart';
import 'widgets/smart_skip_config_dialog.dart';
import 'widgets/ssl_whitelist_dialog.dart';
import 'widgets/thumbnail_scan_config_dialog.dart';

/// Null means permission/capabilities are still being loaded.
bool? canOpenSettingsPage(WidgetRef ref, SettingsPage page) {
  if (page.section != SettingsSection.server) return true;
  // The shell hydrates the authenticated user on a cold settings entry.
  // Do not reject a deep link based on global settings while that is pending.
  if (ref.watch(currentUserGuidProvider) == null) {
    return ref.watch(userInfoProvider).valueOrNull == null ? null : false;
  }
  final settings = ref.watch(settingsProvider);
  if (!settings.flyNarwhalServerEnabled ||
      settings.flyNarwhalServerBaseUrl.isEmpty ||
      !ref.watch(flyNarwhalCanWriteServerConfigProvider)) {
    return false;
  }
  if (settings.hasFlyNarwhalAuthCode &&
      FlyNarwhalClientCode.isFnk2(
        ref.read(settingsProvider.notifier).getFlyNarwhalAuthCode(),
      ) &&
      ref.watch(flyNarwhalClientCodeMetaProvider) == null) {
    return false;
  }
  final capabilities = ref.watch(flyNarwhalServerCapabilitiesProvider);
  if (capabilities.isLoading) return null;
  final value = capabilities.valueOrNull;
  return switch (page) {
    SettingsPage.thumbnailScan ||
    SettingsPage.cron ||
    SettingsPage.directories ||
    SettingsPage.failures => value?.supportsThumbnailScheduling ?? false,
    SettingsPage.gpu => value?.supportsGlobalGpuDecode ?? false,
    _ => value?.supportsModernContract ?? false,
  };
}

class SettingsSubpage extends ConsumerWidget {
  const SettingsSubpage({super.key, required this.page, required this.state});

  final SettingsPage page;
  final GoRouterState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final allowed = canOpenSettingsPage(ref, page);
    if (allowed == null) return const Center(child: ProgressRing());
    if (!allowed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
          context.go(page.section.path);
        }
      });
      return const SizedBox.shrink();
    }
    final scan = switch (page) {
      SettingsPage.cron || SettingsPage.directories || SettingsPage.failures =>
        ref.watch(thumbnailScanConfigControllerProvider).config.valueOrNull,
      _ => null,
    };
    final extra = state.extra;
    final runId =
        int.tryParse(state.uri.queryParameters['run'] ?? '') ?? scan?.lastRunId;
    final form = switch (page) {
      SettingsPage.shortcuts => const ShortcutSettingsDialog(inline: true),
      SettingsPage.smartSkip => const SmartSkipConfigDialog(inline: true),
      SettingsPage.dandanplay => const DanmuDandanSourceDialog(inline: true),
      SettingsPage.fallbackServers => const DanmuFallbackServersDialog(
        inline: true,
      ),
      SettingsPage.thumbnailScan => const ThumbnailScanConfigDialog(
        inline: true,
      ),
      SettingsPage.gpu => const GpuDecodeConfigDialog(inline: true),
      SettingsPage.certificates => const SslWhitelistDialog(inline: true),
      SettingsPage.changelog => const ChangelogContent(),
      SettingsPage.cron => CronGeneratorDialog(
        inline: true,
        initialExpression: extra is String ? extra : scan?.cron,
      ),
      SettingsPage.directories => const ScanDirectoriesPage(),
      SettingsPage.failures =>
        runId == null
            ? Text(l10n.loadFailedTitle)
            : ThumbnailScanFailuresContent(runId: runId),
      SettingsPage.editServer => DanmuFallbackServerEditor(
        id: state.uri.queryParameters['id'],
      ),
    };

    final key = ValueKey('settings-page-${page.segment}');
    const padding = EdgeInsets.fromLTRB(32, 20, 32, 24);
    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SettingsBreadcrumb(page: page),
            const SizedBox(height: 12),
            Semantics(
              header: true,
              child: Text(
                page.label(l10n),
                style: FluentTheme.of(context).typography.title,
              ),
            ),
            SizedBox(
              height:
                  page == SettingsPage.shortcuts ||
                      page == SettingsPage.smartSkip
                  ? 20 - SettingsRestoreSection.restoreInset
                  : 20,
            ),
            if (page == SettingsPage.changelog)
              Expanded(
                child: SettingsCard(
                  padding: const EdgeInsets.fromLTRB(24, 12, 12, 12),
                  child: form,
                ),
              )
            else if (page == SettingsPage.failures)
              SettingsCard.form(child: form)
            else
              form,
          ],
        ),
      ),
    );
    final changelog = page == SettingsPage.changelog;
    return SettingsCardTheme(
      appearance: ref.watch(settingsProvider.select((s) => s.appearanceTheme)),
      enableBackdrop: changelog,
      child: changelog
          ? Padding(key: key, padding: padding, child: content)
          : SingleChildScrollView(key: key, padding: padding, child: content),
    );
  }
}

class SettingsBreadcrumb extends StatelessWidget {
  const SettingsBreadcrumb({super.key, required this.page});

  final SettingsPage page;

  void _navigate(BuildContext context, String path) {
    final router = GoRouter.of(context);
    final top = router.routerDelegate.currentConfiguration.last;
    if (path == page.parentPath &&
        top is ImperativeRouteMatch &&
        router.canPop()) {
      router.pop();
    } else {
      router.go(path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = FluentTheme.of(context);
    final style = theme.typography.caption?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
    );
    final ancestors = [
      (l10n.settingsTitle, page.section.path),
      (page.section.label(l10n), page.section.path),
      if (page.parent case final parent?) (parent.label(l10n), parent.path),
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (index, (label, path)) in ancestors.indexed) ...[
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: HyperlinkButton(
              key: ValueKey('settings-breadcrumb-$index'),
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              onPressed: () => _navigate(context, path),
              child: Text(
                label,
                style: style?.copyWith(
                  color: theme.resources.textFillColorSecondary,
                ),
              ),
            ),
          ),
          Icon(
            FluentIcons.chevron_right,
            size: 13,
            color: theme.resources.textFillColorTertiary,
          ),
        ],
        Text(page.label(l10n), style: style),
      ],
    );
  }
}
