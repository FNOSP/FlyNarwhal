import 'appearance_theme_picker.dart';

import 'package:go_router/go_router.dart';

import 'dart:async';
import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/ui/shared/glass_dropdown_button.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/network/fly_narwhal_client_code.dart';
import '../../../core/config/native_composition_config.dart';
import '../../../data/models/fly_narwhal/index.dart';
import '../../../data/storage/update_settings_store.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../providers/fly_narwhal_client_auth.dart';
import '../../../providers/fly_narwhal_server_capabilities.dart';
import '../../../providers/fly_narwhal_server_update_available_notifier.dart';
import '../../../providers/providers.dart';
import '../../../providers/update_providers.dart';
import '../../../providers/update_settings_provider.dart';
import '../update/update_badge.dart';
import '../update/update_dialog.dart';
import '../update/update_state.dart';
import '../../settings/app_language.dart';
import '../../settings/settings_section.dart';
import '../../settings/settings_page.dart';
import '../../settings/ui_font_scale.dart';
import '../../shared/common/app_loading_progress_ring.dart';
import '../../shared/toast.dart';
import '../../shared/hover_tip.dart';
import '../../shared/tip_box.dart';
import '../../shared/dialogs/app_dialog.dart';
import 'widgets/card_expander_item.dart';
import 'widgets/segmented_slider.dart';
import 'widgets/support_author_item.dart';
import 'widgets/cron/cron_description.dart';

import 'package:fly_narwhal/ui/shared/app_button.dart';
import 'package:fly_narwhal/ui/shared/semi_icons.dart';

import 'widgets/settings_glass_controls.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.section = SettingsSection.account});

  final SettingsSection section;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  final ScrollController _scrollController = ScrollController();

  final FocusNode _flyNarwhalServerUrlFocusNode = FocusNode();
  final TextEditingController _flyNarwhalServerUrlController =
      TextEditingController();
  bool _savingFlyNarwhalAuthCode = false;
  final TextEditingController _flyNarwhalAuthCodeController =
      TextEditingController();
  bool _danmuSourceConfigLoadRequested = false;
  bool _thumbnailScanConfigLoadRequested = false;

  /// The GPU decode card's summary needs both the GPU list and the global
  /// setting; fetched once per screen life.
  bool _gpuDecodeConfigLoadRequested = false;
  bool _capabilitiesProbeRequested = false;
  bool _clientCodeRefreshInFlight = false;
  String? _lastProbedFlyNarwhalServerUrl;
  bool _isFlyNarwhalAuthCodeVisible = false;
  List<String> _availableLogDates = const <String>[];
  String? _selectedLogDate;
  bool _isExportingLogs = false;
  String? _logExportErrorMessage;
  bool _isResettingImageCache = false;

  /// Last native composition mode picked in the settings UI, so the segmented
  /// slider reflects it without waiting for a rebuild from the store.
  NativeCompositionMode? _nativeCompositionModeDraft;

  /// 「字体大小」所在的行。改字号会让它上方所有行重新排版，用这个 key
  /// 量出该行的位置，把滚动偏移补偿回去，避免它从指针下方跑掉。
  ///
  /// 这里刻意用 [ValueKey] 而不是 [GlobalKey]：切换字号时 [MediaQuery] 的
  /// textScaler 会整段换掉，列表子树随之重建。GlobalKey 会驱动框架去
  /// inactive 队列里「认领」旧 element（[Element._retakeInactiveElement]），
  /// 而这一步一旦与布局中的 LayoutBuilder 重入交错，就会命中
  /// `_InactiveElements.remove` 的断言并把整页打进错误屏。同类型的 key
  /// 既能让框架就地更新这一行，又不牵动 element 的跨父级迁移。
  final Key _fontScaleRowKey = const ValueKey('settings-ui-font-scale-row');

  /// 待补偿的字号切换：切换前该行在内容坐标中的位置和目标字号。
  /// 等 build 观察到新字号真正排版生效后才消费。
  ({double baselineOffsetInContent, String target})? _pendingFontScaleAnchor;

  /// 已解除钉住的补偿基准：等 release 那一帧真正按新字号排完版，再用它
  /// 和 [baselineOffsetInContent] 的差值去改滚动偏移。
  ///
  /// 必须分成「记录基准 / 解除钉住 / 事后测量」三步，不能揉进一帧：
  /// `setState` 只是把 element 标脏，并不当场重排；在同一帧紧接着量到的
  /// 仍是旧字号的几何，差值恒为 0，补偿就成了空操作。
  double? _fontScaleAnchorBaselineToSettle;

  /// 补偿进行中：列表暂时沿用的缩放系数。
  ///
  /// 行高与字号不是线性关系（实测 0.85/1.0/1.25 对应 74/77/87px），位移
  /// 只能等新排版量出来才知道；而 Flutter 的度量都在排版之后，所以
  /// 「先量后补」必然晚一帧。让列表在补偿落地前保持旧字号排版，就根本
  /// 不会产生那一帧的位移，也就没有可感知的跳动或闪烁。
  double? _listFontScaleFactorForLayout;

  @override
  void initState() {
    super.initState();
    _flyNarwhalServerUrlFocusNode.addListener(_saveServerAddressOnBlur);
    _flyNarwhalServerUrlController.text = ref
        .read(settingsProvider)
        .flyNarwhalServerBaseUrl;

    // Cache available log dates once so the export picker stays stable.
    _availableLogDates = ref
        .read(errorLogExporterProvider)
        .getAvailableLogDates();
    if (_availableLogDates.isNotEmpty) {
      _selectedLogDate = _availableLogDates.first;
    }

    // Ask the server for its version on entry, so the cards that only exist on
    // 2.0.0-or-newer servers are drawn from a fresh answer rather than from
    // whatever the last probe (possibly a different server) left behind.
    // The auth code's scope is refreshed on the same beat: an admin can flip
    // it to read-only at any time, and only /me can tell us.
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _probeCapabilities();
      unawaited(_refreshClientCodeInfo());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flyNarwhalAuthCodeController.dispose();
    _flyNarwhalServerUrlController.dispose();
    _flyNarwhalServerUrlFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Coming back to the foreground is the one moment the page can learn that
  /// the code changed while it sat there (e.g. the admin page in a browser).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshClientCodeInfo());
    }
  }

  /// Re-reads the auth code's metadata; the page keeps drawing the previous
  /// snapshot until the answer lands, so nothing flickers.
  Future<ClientCodeRefreshOutcome> _refreshClientCodeInfo() async {
    if (!mounted || _clientCodeRefreshInFlight) {
      return ClientCodeRefreshOutcome.skipped;
    }
    _clientCodeRefreshInFlight = true;
    try {
      return await ref.refresh(clientCodeInfoProbeProvider.future);
    } finally {
      _clientCodeRefreshInFlight = false;
    }
  }

  /// Requests the server version unless the server isn't fully configured.
  ///
  /// The answer flips the 2.0.0-gated cards; it is deliberately not cached
  /// across entries, because the server may have been updated or replaced.
  /// A failed probe is reported with a toast — only the explicit test button
  /// reports success, so silent background probes do not toast on every entry.
  void _probeCapabilities() {
    final settings = ref.read(settingsProvider);
    final baseUrl = settings.flyNarwhalServerBaseUrl;
    if (!settings.flyNarwhalServerEnabled || baseUrl.isEmpty) {
      return;
    }
    if (!settings.hasFlyNarwhalAuthCode) {
      return;
    }
    if (baseUrl != _lastProbedFlyNarwhalServerUrl) {
      _lastProbedFlyNarwhalServerUrl = baseUrl;
      _capabilitiesProbeRequested = true;
    }
    if (!_capabilitiesProbeRequested || !mounted) {
      return;
    }
    unawaited(_runCapabilitiesProbe());
  }

  Future<void> _runCapabilitiesProbe() async {
    final guid = ref.read(currentUserGuidProvider);
    if (guid == null) return;
    final session = ref.read(authRefreshProvider);
    final result = await probeFlyNarwhalServer(ref);
    if (!mounted ||
        ref.read(currentUserGuidProvider) != guid ||
        ref.read(authRefreshProvider) != session) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    showServerUpdateAvailableToast(
      ref,
      l10n,
      ref.read(flyNarwhalServerUpdateAvailableProvider),
    );
    final failure = result.failure;
    if (failure == null) return;
    ref
        .read(toastManagerProvider.notifier)
        .showToast(
          l10n.settingsServerVersionProbeFailed(
            failure == serverReturnedNoVersion
                ? l10n.connectionTestNoVersion
                : localizedAuthError(l10n, result.failureCode) ?? failure,
          ),
          type: ToastType.failed,
          category: 'fly-narwhal-version',
          coalesce: true,
        );
  }

  Future<void> _onProxyPresetChanged(String value, String? userGuid) async {
    if (!mounted || ref.read(currentUserGuidProvider) != userGuid) return;
    final notifier = ref.read(updateSettingsProvider.notifier);
    try {
      await notifier.setProxyUrl(value);
    } on FormatException catch (error) {
      if (!mounted) return;
      ref
          .read(toastManagerProvider.notifier)
          .showToast(
            error.message,
            type: ToastType.failed,
            category: 'update-proxy',
          );
      return;
    }
    // The update controller reads the shared preferences when a download
    // starts; writing the same value through it again can race a switch change.
  }

  /// One-line state of the two dandanplay sources for the settings card, e.g.
  /// "官方服务 · 已启用（优先）  中转服务 · 已停用".
  String _dandanSourceSummary(AppLocalizations l10n) {
    final config = ref
        .watch(danmuSourceConfigControllerProvider)
        .config
        .valueOrNull;
    if (config == null) return l10n.settingsDanmuDandanSourceCaption;
    final account = config.dandanAccount;
    final relay = config.dandan;
    if (!account.enabled && !relay.enabled) {
      return l10n.danmuDandanNoneEnabled;
    }
    // Mark the source the server will actually search first, not the stored
    // priority: a preference stranded on a switched-off source is skipped.
    final storedOfficialPreferred =
        account.priority == 0 ||
        (account.priority == null && relay.priority != 0);
    final officialWins =
        account.enabled && (storedOfficialPreferred || !relay.enabled);
    return [
      _dandanSourceState(
        l10n,
        l10n.danmuDandanOfficialTitle,
        account.enabled,
        officialWins,
      ),
      _dandanSourceState(
        l10n,
        l10n.danmuDandanRelayTitle,
        relay.enabled,
        !officialWins,
      ),
    ].join('  ');
  }

  String _dandanSourceState(
    AppLocalizations l10n,
    String title,
    bool enabled,
    bool preferred,
  ) {
    final state = enabled
        ? l10n.danmuDandanStatusEnabled
        : l10n.danmuDandanStatusDisabled;
    return preferred && enabled
        ? '$title · $state（${l10n.danmuDandanStatusPreferred}）'
        : '$title · $state';
  }

  /// One-line state of the scheduled thumbnail scan for the settings card,
  /// e.g. "每天 03:00 · 2 个目录" or "未配置".
  String _thumbnailScanCaption(AppLocalizations l10n) {
    final config = ref
        .watch(thumbnailScanConfigControllerProvider)
        .config
        .valueOrNull;
    if (config == null) return l10n.settingsThumbnailScanCaption;
    if (config.cron.isEmpty && config.dirs.isEmpty) {
      return l10n.settingsThumbnailScanCaptionNone;
    }
    final schedule = describeCron(config.cron, l10n) ?? config.cron;
    final base = config.enabled
        ? l10n.settingsThumbnailScanCaptionEnabled(schedule, config.dirs.length)
        : l10n.settingsThumbnailScanCaptionDisabled(
            schedule,
            config.dirs.length,
          );
    return config.isBusy
        ? '$base · ${l10n.settingsThumbnailScanCaptionScanning}'
        : base;
  }

  /// One-line state of the server-wide GPU decode setting, e.g.
  /// "已开启 · Intel UHD Graphics" or "已关闭 · 使用 CPU 处理".
  String _gpuDecodeCaption(AppLocalizations l10n) {
    final state = ref.watch(gpuDecodeConfigControllerProvider);
    final config = state.config.valueOrNull;
    final info = ref
        .watch(smartSkipConfigControllerProvider)
        .hardwareAcceleration
        .valueOrNull;
    // Nothing trustworthy to describe: still loading, or the read failed.
    if (state.loadError != null) return l10n.settingsGpuDecodeUnavailable;
    if (config == null) return l10n.settingsGpuDecodeCaption;
    if (!config.hwAccelEnabled) return l10n.settingsGpuDecodeCaptionOff;
    var id = config.hwAccel;
    if (id == 'none' || id.isEmpty) return l10n.settingsGpuDecodeCaptionOff;
    // A stored selection that is gone shows the GPU it falls back to.
    if (id == 'auto') {
      final resolved = config.resolvedGpu;
      if (resolved == 'none' || resolved.isEmpty) {
        return l10n.settingsGpuDecodeCaptionOff;
      }
      id = resolved;
    }
    var deviceName = id;
    for (final HardwareAccelerationDevice device
        in info?.devices ?? const <HardwareAccelerationDevice>[]) {
      if (device.id == id) deviceName = device.name;
    }
    final base = l10n.settingsGpuDecodeCaptionOn(deviceName);
    return config.hwAccelCpuFallback
        ? '$base · ${l10n.settingsGpuDecodeCaptionCpuFallback}'
        : base;
  }

  /// How many videos the last scan failed to generate sprites for, or 0 when
  /// it had no failures (or has never run). A wholly failed run with no
  /// per-file count still counts as 1 so the badge shows something.
  int _thumbnailScanFailureCount() {
    final config = ref
        .watch(thumbnailScanConfigControllerProvider)
        .config
        .valueOrNull;
    if (config == null) return 0;
    if (config.lastFailedCount > 0) return config.lastFailedCount;
    return config.lastStatus == ThumbnailScanConfig.lastStatusFailed ? 1 : 0;
  }

  /// Small solid red dot shown next to the settings row's title when the last
  /// scan had generation failures; hovering explains the count.
  Widget _thumbnailScanFailureBadge(AppLocalizations l10n) {
    return TipBox(
      message: l10n.settingsThumbnailScanFailureBadgeTip(
        _thumbnailScanFailureCount(),
      ),
      maxWidth: 260,
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFFE81123),
        ),
      ),
    );
  }

  /// Caption for the auth-code row: activated FNK2 codes show name/expiry/scope;
  /// legacy FN1 codes keep the original "filled" text.
  String _authCodeCaption(AppLocalizations l10n, SettingsState settings) {
    if (!settings.hasFlyNarwhalAuthCode) {
      return l10n.settingsServerAuthCodePrompt;
    }
    final meta = ref.watch(flyNarwhalClientCodeMetaProvider);
    if (meta == null) {
      return l10n.settingsServerAuthCodeFilled;
    }
    final expiry = meta.permanent
        ? l10n.settingsServerAuthCodePermanent
        : (meta.expireTime == null
              ? '—'
              : DateTime.fromMillisecondsSinceEpoch(meta.expireTime!)
                    .toLocal()
                    .toString()
                    .split('.')
                    .first);
    final scope = meta.isReadOnly
        ? l10n.settingsServerAuthCodeScopeReadOnly
        : l10n.settingsServerAuthCodeScopeReadWrite;
    return '${meta.name} · $expiry · $scope';
  }

  void _openFlyNarwhalAuthCodeDialog() {
    final l10n = AppLocalizations.of(context);
    _flyNarwhalAuthCodeController.text = ref
        .read(settingsProvider.notifier)
        .getFlyNarwhalAuthCode();
    _isFlyNarwhalAuthCodeVisible = false;
    showAppDialog(
      context: context,
      title: l10n.settingsServerAuthCodePrompt,
      content: StatefulBuilder(
        builder: (context, setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.settingsServerAuthCodeLabel),
            const SizedBox(height: 12),
            SettingsGlassTextBox(
              inputKey: const ValueKey('settings-fly-narwhal-auth-code-input'),
              controller: _flyNarwhalAuthCodeController,
              obscureText: !_isFlyNarwhalAuthCodeVisible,
              suffix: AppIconButton(
                icon: Icon(
                  _isFlyNarwhalAuthCodeVisible
                      ? FluentIcons.view
                      : FluentIcons.hide3,
                ),
                onPressed: () {
                  setDialogState(() {
                    _isFlyNarwhalAuthCodeVisible =
                        !_isFlyNarwhalAuthCodeVisible;
                  });
                },
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.settingsServerAuthCodeHint,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      secondaryButtonText: l10n.commonCancel,
      primaryButtonText: l10n.commonConfirm,
      onPrimaryPressed: _saveFlyNarwhalAuthCode,
      autoDismiss: true,
      // 授权码约 48 字符，默认 460 宽度放不下；按实测留出约 5 字符余量。
      constraints: const BoxConstraints(
        minWidth: 480,
        maxWidth: 500,
        maxHeight: 720,
      ),
    );
  }

  void _saveServerAddressOnBlur() {
    if (!mounted || _flyNarwhalServerUrlFocusNode.hasFocus) return;
    final address = _flyNarwhalServerUrlController.text.trim();
    if (address == ref.read(settingsProvider).flyNarwhalServerBaseUrl) return;
    ref.read(settingsProvider.notifier).setFlyNarwhalServerBaseUrl(address);
  }

  Future<void> _saveFlyNarwhalAuthCode() async {
    final l10n = AppLocalizations.of(context);
    final code = _flyNarwhalAuthCodeController.text.trim();
    final notifier = ref.read(settingsProvider.notifier);

    if (_savingFlyNarwhalAuthCode || code == notifier.getFlyNarwhalAuthCode()) {
      return;
    }
    _savingFlyNarwhalAuthCode = true;
    try {
      // FNK2 codes activate against the server before being saved; FN1 legacy
      // codes save directly (old servers have no activation endpoint).
      if (FlyNarwhalClientCode.isFnk2(code)) {
        final baseUrl = ref.read(settingsProvider).flyNarwhalServerBaseUrl;
        if (baseUrl.isEmpty) {
          ref
              .read(toastManagerProvider.notifier)
              .showToast(
                l10n.toastServerCredentialsRequired,
                type: ToastType.failed,
              );
          return;
        }
        // Install the new code first so the probe itself signs with Fnauth:
        // an old server answers 401 (no Fnauth support) → "upgrade the server";
        // a new server answers the version → proceed to activation. Roll the
        // previous code back on any failure.
        final previousCode = notifier.getFlyNarwhalAuthCode();
        await notifier.setFlyNarwhalAuthCode(code);
        final probe = await probeFlyNarwhalServer(ref);
        if (!probe.capabilities.versionKnown) {
          await notifier.setFlyNarwhalAuthCode(previousCode);
          if (!mounted) return;
          ref
              .read(toastManagerProvider.notifier)
              .showToast(l10n.authCodeServerTooOld, type: ToastType.failed);
          return;
        }
        final deviceLabel = Platform.localHostname;
        final error = await activateFlyNarwhalClientCode(
          ref,
          code: code,
          deviceLabel: deviceLabel,
        );
        if (error != null) await notifier.setFlyNarwhalAuthCode(previousCode);
        if (!mounted) return;
        if (error != null) {
          ref
              .read(toastManagerProvider.notifier)
              .showToast(error, type: ToastType.failed);
          return;
        }
        ref
            .read(toastManagerProvider.notifier)
            .showToast(l10n.authCodeActivateSuccess, type: ToastType.success);
        return;
      }

      await notifier.setFlyNarwhalAuthCode(code);
      await ref.read(flyNarwhalSettingsProvider).clearAuthCodeMeta();
      ref.read(flyNarwhalClientCodeMetaProvider.notifier).state = null;
    } finally {
      _savingFlyNarwhalAuthCode = false;
    }
  }

  /// Settings row for the macOS native HDR composition host.
  ///
  /// Persisted per user GUID in [PlayerSettingsManager] (the `<guid>::<key>`
  /// namespace used by the rest of the player settings). A runtime choice
  /// overrides the build-time `NATIVE_COMPOSITION` default; the build default
  /// shows as the effective state when nothing has been stored yet.
  Widget _buildNativeCompositionRow(AppLocalizations l10n) {
    final manager = ref.watch(playerSettingsManagerProvider);
    final buildMode = resolveNativeCompositionBuildMode();
    // The draft mirrors the last value the user picked in this screen life so
    // the slider reflects the selection immediately; it falls back to the
    // persisted value (or the build default) when nothing was picked yet.
    final storedMode = NativeCompositionMode.tryParse(
      manager.getNativeCompositionModeRaw(),
    );
    final effectiveMode =
        _nativeCompositionModeDraft ?? storedMode ?? buildMode;
    return CardExpanderItem(
      key: const ValueKey('settings-native-composition-row'),
      icon: const Icon(FluentIcons.video),
      heading: Text(l10n.settingsNativeCompositionTitle),
      caption: Text(l10n.settingsNativeCompositionCaption),
      trailing: SegmentedSlider<NativeCompositionMode>(
        key: const ValueKey('settings-native-composition-slider'),
        values: NativeCompositionMode.values,
        selected: effectiveMode,
        labelBuilder: (value) => _nativeCompositionModeLabel(l10n, value),
        onChanged: (value) {
          setState(() => _nativeCompositionModeDraft = value);
          unawaited(manager.setNativeCompositionMode(value.value));
        },
      ),
      details: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          l10n.settingsNativeCompositionEffective(
            _nativeCompositionModeLabel(l10n, effectiveMode),
            _nativeCompositionModeLabel(l10n, buildMode),
          ),
          style: FluentTheme.of(context).typography.caption,
        ),
      ),
    );
  }

  String _nativeCompositionModeLabel(
    AppLocalizations l10n,
    NativeCompositionMode mode,
  ) {
    return switch (mode) {
      NativeCompositionMode.off => l10n.settingsNativeCompositionModeOff,
      NativeCompositionMode.probe => l10n.settingsNativeCompositionModeProbe,
      NativeCompositionMode.auto => l10n.settingsNativeCompositionModeAuto,
    };
  }

  Future<void> _resetImageCache() async {
    if (_isResettingImageCache) {
      return;
    }

    setState(() => _isResettingImageCache = true);

    final l10n = AppLocalizations.of(context);
    final container = ProviderScope.containerOf(context);
    try {
      await clearImageCache(ref.read(imageCacheManagerProvider));
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      // Sprite sheets live in a separate on-disk cache, and their decoded
      // copies are held by the per-media controllers, which dispose them
      // safely (the in-memory image cache above knows nothing about either).
      dropAllDecodedSpriteSheets(container);
      await ref.read(thumbnailSpriteCacheProvider).clear();
      if (!mounted) {
        return;
      }
      ref
          .read(toastManagerProvider.notifier)
          .showToast(l10n.settingsGeneralResetImageCacheSuccess);
    } finally {
      if (mounted) {
        setState(() => _isResettingImageCache = false);
      }
    }
  }

  Future<void> _exportErrorLogs() async {
    final selectedLogDate = _selectedLogDate;
    if (selectedLogDate == null || _isExportingLogs) {
      return;
    }

    // Keep export status local so repeated clicks are ignored.
    setState(() {
      _isExportingLogs = true;
      _logExportErrorMessage = null;
    });

    try {
      await ref.read(errorLogExporterProvider).exportErrorLogs(selectedLogDate);
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _logExportErrorMessage = error.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isExportingLogs = false;
        });
      }
    }
  }

  /// 「字体大小」行顶部相对滚动内容原点的偏移。
  ///
  /// 按 key 在视图里的子树中找这一行的 RenderBox，而不是靠 GlobalKey
  /// 持有的 context——见 [_fontScaleRowKey] 上关于切换字号的说明。
  double? _fontScaleRowOffsetInContent() {
    final rowBox = _findFontScaleRowBox();
    final scrollable = _scrollController.position.context.storageContext;
    final viewportBox = scrollable.findRenderObject() as RenderBox?;
    if (rowBox == null || viewportBox == null) return null;
    // 该行在视口坐标系里的 y，加上已滚动距离即内容坐标。
    final rowTopInViewport = rowBox
        .localToGlobal(Offset.zero, ancestor: viewportBox)
        .dy;
    return rowTopInViewport + _scrollController.offset;
  }

  /// 在列表子树里按 key 找到「字体大小」行的 RenderBox。
  RenderBox? _findFontScaleRowBox() {
    final viewport = _scrollController.position.context.storageContext;
    if (!viewport.mounted) return null;
    Element? found;
    void visit(Element element) {
      if (found != null) return;
      if (element.widget.key == _fontScaleRowKey) {
        found = element;
        return;
      }
      element.visitChildren(visit);
    }

    // 从视图往下找：列表内容不含别的同 key 子树，命中即目标行。
    visit(viewport as Element);
    return found?.renderObject as RenderBox?;
  }

  /// 切换字号：先记下该行当前在内容中的位置，等新排版生效后补偿滚动。
  void _applyUiFontScale(SettingsNotifier settingsNotifier, String value) {
    final before = _fontScaleRowOffsetInContent();
    if (before != null) {
      _pendingFontScaleAnchor = (
        baselineOffsetInContent: before,
        target: value,
      );
      // 列表先钉在旧字号上：这一帧不重排，行就不会动。
      setState(() {
        _listFontScaleFactorForLayout = UiFontScale.factorFromValue(
          ref.read(settingsProvider).uiFontScale,
        );
      });
    }
    settingsNotifier.setUiFontScale(value);
  }

  /// [build] 排完版后调用：新字号已进入设置，解除列表的钉住状态。
  ///
  /// 这里只负责两件事：记下「旧排版下该行的基准位置」，然后把
  /// [_listFontScaleFactorForLayout] 归位——后者会让列表在**下一帧**才按
  /// 新字号重排。真正的补偿因此交给 [_applyFontScaleScrollCorrection]
  /// 在随后那一帧里完成。之所以不在这里直接量，是因为 `setState` 只是标脏，
  /// 当场量到的还是旧字号的几何，差值恒为 0。
  void _settleFontScaleAnchor() {
    final pending = _pendingFontScaleAnchor;
    if (pending == null) return;
    // 新字号尚未生效，下一帧再试。
    if (pending.target != ref.read(settingsProvider).uiFontScale) return;
    _pendingFontScaleAnchor = null;
    if (!mounted) return;
    // 此刻列表仍按旧字号排版，量到的位置就是补偿基准。
    final oldLayoutOffset = _fontScaleRowOffsetInContent();
    setState(() => _listFontScaleFactorForLayout = null);
    if (!_scrollController.hasClients || oldLayoutOffset == null) return;
    _fontScaleAnchorBaselineToSettle = oldLayoutOffset;
    // 下一帧列表已按新字号重排，到那时再量、再补。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _applyFontScaleScrollCorrection();
    });
  }

  /// 按新字号重排后的那一帧调用：量出该行的位移并一次性补掉。
  void _applyFontScaleScrollCorrection() {
    final baseline = _fontScaleAnchorBaselineToSettle;
    if (baseline == null) return;
    _fontScaleAnchorBaselineToSettle = null;
    if (!mounted || !_scrollController.hasClients) return;
    final after = _fontScaleRowOffsetInContent();
    if (after == null) return;
    final delta = after - baseline;
    if (delta == 0) return;
    final position = _scrollController.position;
    final target = (position.pixels + delta).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target != position.pixels) {
      _scrollController.jumpTo(target);
    }
  }

  Future<void> _confirmSignOut() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppDialog<bool>(
      context: context,
      type: AppDialogType.confirmation,
      title: l10n.settingsAccountSignOut,
      content: Text(l10n.settingsAccountSignOutConfirm),
      primaryButtonText: l10n.commonConfirm,
      secondaryButtonText: l10n.commonCancel,
      primaryResult: true,
      secondaryResult: false,
    );
    if (confirmed != true || !mounted) {
      return;
    }

    final dataSource = ref.read(userRemoteDataSourceProvider);
    unawaited(dataSource.logout().then((_) {}, onError: (_) {}));

    await ref.read(sessionStateControllerProvider).invalidateSession();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = ref.watch(settingsProvider);
    final hasUserGuid = ref.watch(currentUserGuidProvider) != null;
    final settingsNotifier = ref.read(settingsProvider.notifier);
    final errorLogExporter = ref.watch(errorLogExporterProvider);
    final userInfoAsync = ref.watch(userInfoProvider);
    final connectionTestState = ref.watch(flyNarwhalConnectionTestProvider);

    // Once the connected server is known to carry the danmu source config API,
    // pull the stored values a single time per screen life so the card summary
    // reflects the current sources without opening the dialog. Read-only codes
    // never see (or load) these config cards.
    final canWriteServerConfig = ref.watch(
      flyNarwhalCanWriteServerConfigProvider,
    );
    final supportsModernContract =
        (ref
                .watch(flyNarwhalServerCapabilitiesProvider)
                .valueOrNull
                ?.supportsModernContract ??
            false) &&
        canWriteServerConfig;
    if (supportsModernContract && !_danmuSourceConfigLoadRequested) {
      _danmuSourceConfigLoadRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(danmuSourceConfigControllerProvider.notifier).load();
        }
      });
    }
    // Same pattern for the scheduled thumbnail scan card (server >= 2.1.0):
    // pull the stored config once so the card summary reflects it.
    final supportsThumbnailScheduling =
        (ref
                .watch(flyNarwhalServerCapabilitiesProvider)
                .valueOrNull
                ?.supportsThumbnailScheduling ??
            false) &&
        canWriteServerConfig;
    if (supportsThumbnailScheduling && !_thumbnailScanConfigLoadRequested) {
      _thumbnailScanConfigLoadRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(thumbnailScanConfigControllerProvider.notifier).load();
        }
      });
    }
    // Server-wide GPU decode card (server >= 2.1.0).
    final supportsGlobalGpuDecode =
        (ref
                .watch(flyNarwhalServerCapabilitiesProvider)
                .valueOrNull
                ?.supportsGlobalGpuDecode ??
            false) &&
        canWriteServerConfig;
    if (supportsGlobalGpuDecode && !_gpuDecodeConfigLoadRequested) {
      // Only latch once the load really starts: an early build can see the
      // capability as still probing, and a latch set then would never reload.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _gpuDecodeConfigLoadRequested) return;
        _gpuDecodeConfigLoadRequested = true;
        ref.read(gpuDecodeConfigControllerProvider.notifier).load();
        ref
            .read(smartSkipConfigControllerProvider.notifier)
            .loadHardwareAcceleration();
      });
    }
    final updateState = ref.watch(updateControllerProvider);
    final updateSettingsUserGuid = ref.watch(currentUserGuidProvider);
    final updateSettingsAsync = ref.watch(updateSettingsProvider);
    final updateSettings = updateSettingsAsync.asData?.value;
    final updateSettingsNotifier = ref.read(updateSettingsProvider.notifier);
    final currentVersionAsync = ref.watch(currentAppVersionProvider);
    final canExportLogs =
        errorLogExporter.isSupported && _availableLogDates.isNotEmpty;

    // 这一帧已按新字号排版，据此补偿滚动偏移，把「字体大小」那行钉回
    // 原位。
    if (_pendingFontScaleAnchor != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _settleFontScaleAnchor();
      });
    }

    // A changed address, auth code or enable switch means the previously probed
    // version belongs to a different server, so re-ask. Edits to unrelated
    // settings leave the state untouched and trigger nothing.
    ref.listen<SettingsState>(settingsProvider, (previous, next) {
      if (previous == null) return;
      final changed =
          previous.flyNarwhalServerEnabled != next.flyNarwhalServerEnabled ||
          previous.flyNarwhalServerBaseUrl != next.flyNarwhalServerBaseUrl ||
          previous.hasFlyNarwhalAuthCode != next.hasFlyNarwhalAuthCode;
      if (changed) {
        _probeCapabilities();
      }
    });

    ref.listen<String?>(flyNarwhalServerUpdateAvailableProvider, (_, next) {
      if (next != null) showServerUpdateAvailableToast(ref, l10n, next);
    });

    ref.listen<AsyncValue<String?>>(flyNarwhalConnectionTestProvider, (
      _,
      nextState,
    ) {
      nextState.whenOrNull(
        data: (version) {
          if (version == null) return;
          // The test button asks the server directly for a quick yes/no,
          // bypassing the capability probe. Re-run that probe too so its
          // answer — not just this toast — reaches the version-gated cards.
          unawaited(_runCapabilitiesProbe());
          ref
              .read(toastManagerProvider.notifier)
              .showToast(
                l10n.settingsServerTestSuccess(version),
                type: ToastType.success,
                category: 'fly-narwhal-connection',
              );
          ref.read(flyNarwhalConnectionTestProvider.notifier).clear();
        },
        error: (error, _) {
          final isUnreachable =
              error.toString() == l10n.settingsServerUnreachable;
          ref
              .read(toastManagerProvider.notifier)
              .showToast(
                isUnreachable
                    ? l10n.settingsServerUnreachable
                    : l10n.settingsServerTestConnectFailed('$error'),
                type: ToastType.failed,
                category: 'fly-narwhal-connection',
              );
          ref.read(flyNarwhalConnectionTestProvider.notifier).clear();
        },
      );
    });
    final isTestingFlyNarwhalServer = connectionTestState.isLoading;

    final page = Stack(
      children: [
        ScaffoldPage(
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Same page-title treatment as the home page; PageHeader no
              // longer applies horizontal padding, so it stays aligned with
              // the cards in the centred content column.
              _HorizontalSpace(
                child: PageHeader(title: Text(widget.section.label(l10n))),
              ),
              Expanded(
                // 切换字号时，这一帧的列表先按旧字号排版：整页不重排，
                // 「字体大小」那一行自然不会位移。等 postFrame 里把滚动
                // 偏移补偿好，下一帧两者一起生效，用户看不到中间态。
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(
                      _listFontScaleFactorForLayout ??
                          UiFontScale.factorFromValue(settings.uiFontScale),
                    ),
                  ),
                  child: Scrollbar(
                    controller: _scrollController,
                    child: ListView(
                      controller: _scrollController,
                      primary: false,
                      padding: EdgeInsets.zero,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 24),
                          child: _HorizontalSpace(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (widget.section ==
                                    SettingsSection.account) ...[
                                  GroupedSettingsRows(
                                    children: [
                                      userInfoAsync.when(
                                        data: (user) {
                                          if (user == null) {
                                            return CardExpanderItem(
                                              icon: const Icon(
                                                FluentIcons.contact,
                                              ),
                                              heading: Text(
                                                l10n.settingsAccountUnloaded,
                                              ),
                                              caption: Text(
                                                l10n.settingsAccountUnloadedCaption,
                                              ),
                                            );
                                          }

                                          return CardExpanderItem(
                                            icon: const Icon(
                                              FluentIcons.contact,
                                            ),
                                            heading: Text(
                                              user.username,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            caption: const Text('FN_Media'),
                                            trailing: user.isAdmin == 1
                                                ? const _AdminBadge()
                                                : null,
                                          );
                                        },
                                        loading: () => CardExpanderItem(
                                          heading: Row(
                                            children: [
                                              const AppLoadingProgressRing(
                                                size: 18,
                                              ),
                                              const SizedBox(width: 12),
                                              Text(l10n.commonUserInfoLoading),
                                            ],
                                          ),
                                        ),
                                        error: (e, _) => CardExpanderItem(
                                          icon: const Icon(FluentIcons.error),
                                          heading: Text(
                                            l10n.commonUserInfoLoadFailed,
                                          ),
                                          caption: Text(e.toString()),
                                        ),
                                      ),
                                      CardExpanderItem(
                                        key: const ValueKey('settings-logout'),
                                        icon: const Icon(FluentIcons.sign_out),
                                        heading: Text(
                                          l10n.settingsAccountSignOut,
                                        ),
                                        caption: Text(
                                          l10n.settingsAccountSignOutCaption,
                                        ),
                                        trailing: AppButton(
                                          key: const ValueKey(
                                            'settings-logout-button',
                                          ),
                                          style: ButtonStyle(
                                            foregroundColor:
                                                WidgetStatePropertyAll(
                                                  FluentTheme.of(context)
                                                      .resources
                                                      .systemFillColorCritical,
                                                ),
                                          ),
                                          onPressed: _confirmSignOut,
                                          child: Text(
                                            l10n.settingsAccountSignOut,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (widget.section ==
                                    SettingsSection.appearance) ...[
                                  AppearanceThemePicker(
                                    settings: settings,
                                    enabled: hasUserGuid,
                                    onAddImages:
                                        settingsNotifier.addCustomImages,
                                    onSelectImage:
                                        settingsNotifier.selectCustomTheme,
                                    onDeleteImage:
                                        settingsNotifier.deleteCustomTheme,
                                    onGlassChanged:
                                        settingsNotifier.setCustomGlass,
                                    onAccentChanged:
                                        settingsNotifier.setCustomAccent,
                                    onOpacityChanged:
                                        settingsNotifier.setCustomOpacity,
                                    onBlurChanged:
                                        settingsNotifier.setCustomBlur,
                                    onLiquidGlassTintChanged:
                                        settingsNotifier.setLiquidGlassTint,
                                    onThemeChanged:
                                        settingsNotifier.setAppearanceTheme,
                                    onModeChanged:
                                        settingsNotifier.setAppearanceMode,
                                  ),
                                  const SizedBox(height: 16),
                                  GroupedSettingsRows(
                                    title: l10n.settingsGroupPlayer,
                                    children: [
                                      CardExpanderItem(
                                        icon: const Icon(FluentIcons.blur),
                                        heading: Text(
                                          l10n.settingsAppearanceDetailsLiquidGlass,
                                        ),
                                        caption: Text(
                                          l10n.settingsAppearanceDetailsLiquidGlassCaption,
                                        ),
                                        trailing: SettingsGlassSwitch(
                                          key: const ValueKey(
                                            'settings-player-details-liquid-glass-toggle',
                                          ),
                                          semanticLabel: l10n
                                              .settingsAppearanceDetailsLiquidGlass,
                                          value:
                                              settings.playerDetailsLiquidGlass,
                                          onChanged: (v) => settingsNotifier
                                              .setPlayerDetailsLiquidGlass(v),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (widget.section ==
                                    SettingsSection.general) ...[
                                  GroupedSettingsRows(
                                    children: [
                                      CardExpanderItem(
                                        icon: const Icon(
                                          FluentIcons.locale_language,
                                        ),
                                        heading: Text(
                                          l10n.settingsLanguageTitle,
                                        ),
                                        caption: Text(
                                          l10n.settingsLanguageCaption,
                                        ),
                                        trailing: GlassDropDownButton(
                                          key: const ValueKey(
                                            'settings-language-dropdown',
                                          ),
                                          title: Text(
                                            AppLanguage.labelFromValue(
                                              settings.language,
                                            ),
                                          ),
                                          items: AppLanguage.values
                                              .map(
                                                (value) => MenuFlyoutItem(
                                                  text: Text(
                                                    AppLanguage.labelFromValue(
                                                      value,
                                                    ),
                                                  ),
                                                  onPressed: () =>
                                                      settingsNotifier
                                                          .setLanguage(value),
                                                ),
                                              )
                                              .toList(),
                                        ),
                                      ),
                                      CardExpanderItem(
                                        key: _fontScaleRowKey,
                                        icon: const Icon(FluentIcons.font_size),
                                        heading: Text(
                                          l10n.settingsGeneralFontSize,
                                        ),
                                        caption: Text(
                                          l10n.settingsGeneralFontSizeCaption,
                                        ),
                                        trailing: SegmentedSlider<String>(
                                          key: const ValueKey(
                                            'settings-ui-font-scale',
                                          ),
                                          values: UiFontScale.values,
                                          selected: settings.uiFontScale,
                                          labelBuilder: (value) =>
                                              UiFontScale.labelFromValue(
                                                value,
                                                l10n,
                                              ),
                                          onChanged: (value) =>
                                              _applyUiFontScale(
                                                settingsNotifier,
                                                value,
                                              ),
                                        ),
                                      ),
                                      CardExpanderItem(
                                        icon: const Icon(
                                          FluentIcons.keyboard_classic,
                                        ),
                                        heading: Text(
                                          l10n.settingsGeneralShortcuts,
                                        ),
                                        caption: Text(
                                          l10n.settingsGeneralShortcutsCaption,
                                        ),
                                        navigationKey: const ValueKey(
                                          'settings-shortcuts-open',
                                        ),
                                        showsChevron: true,
                                        onPressed: () => context.go(
                                          SettingsPage.shortcuts.path,
                                        ),
                                      ),
                                      CardExpanderItem(
                                        icon: Builder(
                                          builder: (context) {
                                            final iconColor = IconTheme.of(
                                              context,
                                            ).color;
                                            return SvgPicture.asset(
                                              'assets/icons/fluent/refresh_cache.svg',
                                              width: 16,
                                              height: 16,
                                              excludeFromSemantics: true,
                                              colorFilter: iconColor == null
                                                  ? null
                                                  : ColorFilter.mode(
                                                      iconColor,
                                                      BlendMode.srcIn,
                                                    ),
                                            );
                                          },
                                        ),
                                        heading: Text(
                                          l10n.settingsGeneralResetImageCache,
                                        ),
                                        caption: Text(
                                          l10n.settingsGeneralResetImageCacheCaption,
                                        ),
                                        trailing: AppButton(
                                          key: const ValueKey(
                                            'settings-reset-image-cache',
                                          ),
                                          onPressed: _isResettingImageCache
                                              ? null
                                              : _resetImageCache,
                                          child: Text(
                                            l10n.settingsGeneralResetImageCacheButton,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  GroupedSettingsRows(
                                    title: l10n.settingsGroupNativeComposition,
                                    children: [
                                      _buildNativeCompositionRow(l10n),
                                    ],
                                  ),
                                ],
                                if (widget.section ==
                                    SettingsSection.server) ...[
                                  GroupedSettingsRows(
                                    title: l10n.settingsGroupConnection,
                                    children: [
                                      CardExpanderItem(
                                        key: const ValueKey(
                                          'settings-fly-narwhal-enabled',
                                        ),
                                        icon: const Icon(FluentIcons.server),
                                        heading: Text(
                                          l10n.settingsServerEnable,
                                        ),
                                        caption: Text(
                                          l10n.settingsServerEnableCaption,
                                        ),
                                        trailing: SettingsGlassSwitch(
                                          key: const ValueKey(
                                            'settings-fly-narwhal-enabled-switch',
                                          ),
                                          semanticLabel:
                                              l10n.settingsServerEnable,
                                          value:
                                              settings.flyNarwhalServerEnabled,
                                          onChanged: settingsNotifier
                                              .setFlyNarwhalServerEnabled,
                                          content: Text(
                                            settings.flyNarwhalServerEnabled
                                                ? l10n.settingsAboutOpen
                                                : l10n.settingsAboutClose,
                                          ),
                                        ),
                                      ),
                                      if (settings.flyNarwhalServerEnabled) ...[
                                        CardExpanderItem(
                                          key: const ValueKey(
                                            'settings-fly-narwhal-url',
                                          ),
                                          icon: const Icon(FluentIcons.globe),
                                          heading: Text(
                                            l10n.settingsServerAddress,
                                          ),
                                          caption: Text(
                                            l10n.settingsServerAddressIncomplete,
                                          ),
                                          trailing: SizedBox(
                                            width: 360,
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: SettingsGlassTextBox(
                                                    inputKey: const ValueKey(
                                                      'settings-fly-narwhal-url-input',
                                                    ),
                                                    controller:
                                                        _flyNarwhalServerUrlController,
                                                    focusNode:
                                                        _flyNarwhalServerUrlFocusNode,
                                                    placeholder: 'http://192.168.1.1:5365',
                                                    onTapOutside: (_) =>
                                                        _flyNarwhalServerUrlFocusNode
                                                            .unfocus(),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                AppButton(
                                                  key: const ValueKey(
                                                    'settings-fly-narwhal-test',
                                                  ),
                                                  onPressed:
                                                      isTestingFlyNarwhalServer
                                                      ? null
                                                      : () async {
                                                          final baseUrl =
                                                              _flyNarwhalServerUrlController
                                                                  .text;
                                                          final missingUrl =
                                                              baseUrl
                                                                  .trim()
                                                                  .isEmpty;
                                                          final missingAuthCode =
                                                              !settings
                                                                  .hasFlyNarwhalAuthCode;
                                                          // Guard: require both URL and auth code before testing
                                                          if (missingUrl ||
                                                              missingAuthCode) {
                                                            ref
                                                                .read(
                                                                  toastManagerProvider
                                                                      .notifier,
                                                                )
                                                                .showToast(
                                                                  buildFlyNarwhalConfigWarning(
                                                                    AppLocalizations.of(
                                                                      context,
                                                                    ),
                                                                    missingUrl:
                                                                        missingUrl,
                                                                    missingAuthCode:
                                                                        missingAuthCode,
                                                                  ),
                                                                  type: ToastType
                                                                      .warning,
                                                                  category: 'fly-narwhal-config',
                                                                );
                                                            return;
                                                          }
                                                          await settingsNotifier
                                                              .setFlyNarwhalServerBaseUrl(
                                                                baseUrl,
                                                              );
                                                          await ref
                                                              .read(
                                                                flyNarwhalConnectionTestProvider
                                                                    .notifier,
                                                              )
                                                              .testConnection(
                                                                baseUrl,
                                                              );
                                                        },
                                                  child: Text(
                                                    isTestingFlyNarwhalServer
                                                        ? l10n.settingsServerTesting
                                                        : l10n.settingsServerTest,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        CardExpanderItem(
                                          key: const ValueKey(
                                            'settings-fly-narwhal-auth-code',
                                          ),
                                          icon: const Icon(
                                            FluentIcons.permissions,
                                          ),
                                          heading: Row(
                                            children: [
                                              Text(l10n.settingsServerAuthCode),
                                              const SizedBox(width: 6),
                                              HoverTip(
                                                tipText: l10n
                                                    .settingsServerAuthCodeHelp,
                                              ),
                                            ],
                                          ),
                                          caption: Text(
                                            _authCodeCaption(l10n, settings),
                                          ),
                                          trailing: AppButton(
                                            key: const ValueKey(
                                              'settings-fly-narwhal-auth-code-edit',
                                            ),
                                            onPressed:
                                                _openFlyNarwhalAuthCodeDialog,
                                            child: Text(
                                              l10n.settingsServerAuthCodePlaceholder,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (settings.flyNarwhalServerEnabled &&
                                      !canWriteServerConfig)
                                    InfoBar(
                                      title: Text(l10n.authCodeReadOnly),
                                      severity: InfoBarSeverity.info,
                                    ),
                                  if (settings.flyNarwhalServerEnabled &&
                                      supportsModernContract) ...[
                                    GroupedSettingsRows(
                                      title: l10n.settingsGroupAnalysis,
                                      children: [
                                        CardExpanderItem(
                                          key: const ValueKey(
                                            'settings-fly-narwhal-smart-skip-config',
                                          ),
                                          icon: const Icon(
                                            FluentIcons.auto_enhance_on,
                                          ),
                                          heading: Text(
                                            l10n.playerSettingsSmartSkipConfig,
                                          ),
                                          caption: Text(
                                            l10n.settingsSmartSkipConfigCaption,
                                          ),
                                          navigationKey: const ValueKey(
                                            'settings-smart-skip-config-open',
                                          ),
                                          showsChevron: true,
                                          onPressed: () => context.go(
                                            SettingsPage.smartSkip.path,
                                          ),
                                        ),
                                      ],
                                    ),
                                    GroupedSettingsRows(
                                      title: l10n.settingsGroupDanmaku,
                                      children: [
                                        CardExpanderItem(
                                          key: const ValueKey(
                                            'settings-fly-narwhal-dandan-source',
                                          ),
                                          icon: const Icon(FluentIcons.comment),
                                          heading: Text(
                                            l10n.settingsDanmuDandanSource,
                                          ),
                                          caption: Text(
                                            _dandanSourceSummary(l10n),
                                          ),
                                          navigationKey: const ValueKey(
                                            'settings-danmu-dandan-open',
                                          ),
                                          showsChevron: true,
                                          onPressed: () => context.go(
                                            SettingsPage.dandanplay.path,
                                          ),
                                        ),
                                        CardExpanderItem(
                                          key: const ValueKey(
                                            'settings-fly-narwhal-fallback-servers',
                                          ),
                                          icon: Builder(
                                            builder: (context) {
                                              final iconColor = IconTheme.of(
                                                context,
                                              ).color;
                                              return Transform.scale(
                                                scale: 1.25,
                                                child: SvgPicture.asset(
                                                  'assets/icons/fluent/danmaku_line.svg',
                                                  width: 16,
                                                  height: 16,
                                                  colorFilter: iconColor == null
                                                      ? null
                                                      : ColorFilter.mode(
                                                          iconColor,
                                                          BlendMode.srcIn,
                                                        ),
                                                ),
                                              );
                                            },
                                          ),
                                          heading: Row(
                                            children: [
                                              Text(
                                                l10n.settingsDanmuFallbackServers,
                                              ),
                                              const SizedBox(width: 6),
                                              HoverTip(
                                                tipText: l10n
                                                    .settingsDanmuFallbackServersHelp,
                                              ),
                                            ],
                                          ),
                                          caption: Text(
                                            l10n.settingsDanmuFallbackServersCaption,
                                          ),
                                          navigationKey: const ValueKey(
                                            'settings-danmu-fallback-open',
                                          ),
                                          showsChevron: true,
                                          onPressed: () => context.go(
                                            SettingsPage.fallbackServers.path,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  if (settings.flyNarwhalServerEnabled &&
                                      supportsThumbnailScheduling)
                                    GroupedSettingsRows(
                                      title: l10n.settingsGroupPreview,
                                      children: [
                                        CardExpanderItem(
                                          key: const ValueKey(
                                            'settings-fly-narwhal-thumbnail-scan',
                                          ),
                                          icon: Builder(
                                            builder: (context) {
                                              final iconColor = IconTheme.of(
                                                context,
                                              ).color;
                                              // Fluent SVG has more internal
                                              // padding than the font glyphs
                                              // used by sibling icons, so scale
                                              // it up while keeping layout size.
                                              return Transform.scale(
                                                scale: 1.25,
                                                child: SvgPicture.asset(
                                                  'assets/icons/fluent/image_search.svg',
                                                  width: 16,
                                                  height: 16,
                                                  colorFilter: iconColor == null
                                                      ? null
                                                      : ColorFilter.mode(
                                                          iconColor,
                                                          BlendMode.srcIn,
                                                        ),
                                                ),
                                              );
                                            },
                                          ),
                                          heading: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                l10n.settingsThumbnailScanTitle,
                                              ),
                                              if (_thumbnailScanFailureCount() >
                                                  0) ...[
                                                const SizedBox(width: 6),
                                                _thumbnailScanFailureBadge(
                                                  l10n,
                                                ),
                                              ],
                                            ],
                                          ),
                                          caption: Text(
                                            _thumbnailScanCaption(l10n),
                                          ),
                                          navigationKey: const ValueKey(
                                            'settings-thumbnail-scan-open',
                                          ),
                                          showsChevron: true,
                                          onPressed: () => context.go(
                                            SettingsPage.thumbnailScan.path,
                                          ),
                                        ),
                                      ],
                                    ),
                                  // Global GPU decode: one switch for every
                                  // server ffmpeg use (analysis + thumbnails).
                                  if (settings.flyNarwhalServerEnabled &&
                                      supportsGlobalGpuDecode)
                                    GroupedSettingsRows(
                                      title: l10n.settingsGroupDecode,
                                      children: [
                                        CardExpanderItem(
                                          key: const ValueKey(
                                            'settings-fly-narwhal-gpu-decode',
                                          ),
                                          icon: Builder(
                                            builder: (context) {
                                              final iconColor = IconTheme.of(
                                                context,
                                              ).color;
                                              return SvgPicture.asset(
                                                'assets/icons/fluent/gpu.svg',
                                                width: 16,
                                                height: 16,
                                                colorFilter: iconColor == null
                                                    ? null
                                                    : ColorFilter.mode(
                                                        iconColor,
                                                        BlendMode.srcIn,
                                                      ),
                                              );
                                            },
                                          ),
                                          heading: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(l10n.settingsGpuDecodeTitle),
                                              const SizedBox(width: 6),
                                              HoverTip(
                                                tipText:
                                                    l10n.settingsGpuDecodeHelp,
                                              ),
                                            ],
                                          ),
                                          caption: Text(
                                            _gpuDecodeCaption(l10n),
                                          ),
                                          navigationKey: const ValueKey(
                                            'settings-gpu-decode-open',
                                          ),
                                          showsChevron: true,
                                          onPressed: () =>
                                              context.go(SettingsPage.gpu.path),
                                        ),
                                      ],
                                    ),
                                ],
                                if (widget.section ==
                                    SettingsSection.privacy) ...[
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 16),
                                    child: Text(
                                      l10n.settingsPrivacyDescription,
                                      style: FluentTheme.of(context)
                                          .typography
                                          .caption,
                                    ),
                                  ),
                                  GroupedSettingsRows(
                                    children: [
                                      CardExpanderItem(
                                        key: const ValueKey(
                                          'settings-ssl-whitelist',
                                        ),
                                        // `currentColor` in an SVG does not read
                                        // IconTheme, so match the neighbouring Fluent
                                        // icons explicitly or the stroke renders in a
                                        // different shade.
                                        icon: SemiIcons.sslCertificate(
                                          size: 18,
                                          color: IconTheme.of(context).color,
                                        ),
                                        heading: Text(
                                          l10n.settingsPrivacySslTitle,
                                        ),
                                        caption: Text(
                                          settings.sslWhitelist.isEmpty
                                              ? l10n.settingsPrivacySslCaption
                                              : l10n.settingsPrivacySslTrustedCount(
                                                  '${settings.sslWhitelist.length}',
                                                ),
                                        ),
                                        navigationKey: const ValueKey(
                                          'settings-ssl-whitelist-open',
                                        ),
                                        showsChevron: true,
                                        onPressed: () => context.go(
                                          SettingsPage.certificates.path,
                                        ),
                                      ),
                                      CardExpanderItem(
                                        icon: Builder(
                                          builder: (context) {
                                            final iconColor = IconTheme.of(
                                              context,
                                            ).color;
                                            return SvgPicture.asset(
                                              'assets/images/statement.svg',
                                              width: 16,
                                              height: 16,
                                              colorFilter: iconColor == null
                                                  ? null
                                                  : ColorFilter.mode(
                                                      iconColor,
                                                      BlendMode.srcIn,
                                                    ),
                                            );
                                          },
                                        ),
                                        heading: Text(
                                          l10n.settingsPrivacyStatement,
                                        ),
                                        caption: Text(
                                          l10n.settingsPrivacyStatementCaption,
                                        ),
                                        onPressed: () => showAppDialog<void>(
                                          context: context,
                                          title: l10n.settingsPrivacyStatement,
                                          content: Text(
                                            l10n.settingsPrivacyStatementBody,
                                          ),
                                          primaryButtonText: l10n.commonGotIt,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (widget.section ==
                                    SettingsSection.about) ...[
                                  GroupedSettingsRows(
                                    title: l10n.settingsGroupAppInfo,
                                    children: [
                                      CardExpanderItem(
                                        key: const ValueKey(
                                          'settings-check-update',
                                        ),
                                        icon: const Icon(FluentIcons.info),
                                        heading: Row(
                                          children: [
                                            Text(l10n.settingsAboutVersion),
                                            if (updateState.hasUpdateBadge) ...[
                                              const SizedBox(width: 6),
                                              const SharedUpdateBadge(
                                                key: ValueKey(
                                                  'settings-update-badge',
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        caption: currentVersionAsync.when(
                                          data: (version) => Text(version),
                                          loading: () => Text(
                                            l10n.settingsAboutVersionLoading,
                                          ),
                                          error: (error, _) => Text(
                                            l10n.settingsAboutVersionUnavailable,
                                          ),
                                        ),
                                        trailing: AppButton(
                                          key: const ValueKey(
                                            'settings-check-update-button',
                                          ),
                                          onPressed:
                                              updateState.phase ==
                                                  UpdatePhase.checking
                                              ? null
                                              : () {
                                                  showUpdateDialog(context);
                                                  ref
                                                      .read(
                                                        updateControllerProvider
                                                            .notifier,
                                                      )
                                                      .checkForUpdates(
                                                        isManual: true,
                                                      );
                                                },
                                          child:
                                              updateState.phase ==
                                                  UpdatePhase.checking
                                              ? const SizedBox(
                                                  width: 18,
                                                  height: 18,
                                                  child: ProgressRing(),
                                                )
                                              : Text(
                                                  l10n.settingsAboutCheckUpdate,
                                                ),
                                        ),
                                      ),
                                      CardExpanderItem(
                                        key: const ValueKey(
                                          'settings-changelog',
                                        ),
                                        showsChevron: true,
                                        icon: const Icon(FluentIcons.history),
                                        heading: Text(
                                          l10n.settingsAboutChangelog,
                                        ),
                                        caption: Text(
                                          l10n.settingsAboutChangelogCaption,
                                        ),
                                        onPressed: () => context.go(
                                          SettingsPage.changelog.path,
                                        ),
                                      ),
                                    ],
                                  ),
                                  SettingsUpdateControls(
                                    key: ValueKey(updateSettingsUserGuid),
                                    settings: updateSettings,
                                    onIncludePrereleaseChanged: (value) async {
                                      await updateSettingsNotifier
                                          .setIncludePrerelease(value);
                                      await ref
                                          .read(
                                            updateControllerProvider.notifier,
                                          )
                                          .handleIncludePrereleaseChanged(
                                            value,
                                          );
                                    },
                                    onAutoDownloadChanged: (value) async {
                                      await updateSettingsNotifier
                                          .setAutoDownload(value);
                                      await ref
                                          .read(
                                            updateControllerProvider.notifier,
                                          )
                                          .handleAutoDownloadChanged(value);
                                    },
                                    onProxyEnabledChanged: (value) async {
                                      await updateSettingsNotifier
                                          .setProxyEnabled(value);
                                    },
                                    onProxyPresetChanged: (value) =>
                                        _onProxyPresetChanged(
                                          value,
                                          updateSettingsUserGuid,
                                        ),
                                  ),
                                  GroupedSettingsRows(
                                    title: l10n.settingsGroupProjectSupport,
                                    children: [
                                      const SupportAuthorItem(),
                                      if (canExportLogs)
                                        CardExpanderItem(
                                          key: const ValueKey(
                                            'settings-log-export',
                                          ),
                                          icon: const Icon(
                                            FluentIcons.download,
                                          ),
                                          heading: Text(
                                            l10n.settingsAboutExportLogs,
                                          ),
                                          caption: Text(
                                            l10n.settingsAboutExportLogsCaption,
                                          ),
                                          trailing: Row(
                                            children: [
                                              Clickable(
                                                child: GlassDropDownButton(
                                                  key: const ValueKey(
                                                    'settings-log-date-dropdown',
                                                  ),
                                                  title: Text(
                                                    _selectedLogDate ?? '',
                                                  ),
                                                  items: _availableLogDates
                                                      .map(
                                                        (
                                                          date,
                                                        ) => MenuFlyoutItem(
                                                          text: Text(date),
                                                          onPressed: () {
                                                            setState(() {
                                                              _selectedLogDate =
                                                                  date;
                                                            });
                                                          },
                                                        ),
                                                      )
                                                      .toList(),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              AppButton(
                                                key: const ValueKey(
                                                  'settings-log-export-button',
                                                ),
                                                onPressed: _isExportingLogs
                                                    ? null
                                                    : _exportErrorLogs,
                                                child: Text(
                                                  l10n.settingsAboutExport,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_logExportErrorMessage != null)
          _DialogOverlay(
            child: ContentDialog(
              key: const ValueKey('settings-log-export-error-dialog'),
              title: Text(l10n.settingsAboutExportError),
              content: Text(_logExportErrorMessage!),
              actions: [
                AppButton(
                  child: Text(l10n.commonConfirm),
                  onPressed: () {
                    setState(() {
                      _logExportErrorMessage = null;
                    });
                  },
                ),
              ],
            ).withOverlayGlass(),
          ),
      ],
    );
    return SettingsCardTheme(appearance: settings.appearanceTheme, child: page);
  }
}

class _AdminBadge extends StatelessWidget {
  const _AdminBadge();

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final background =
        OverlayGlass.paletteOf(context)?.accent ?? theme.accentColor.normal;
    return Container(
      key: const ValueKey('settings-account-admin-badge'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: ShapeDecoration(
        color: background,
        shape: const StadiumBorder(),
      ),
      child: Text(
        AppLocalizations.of(context).settingsAccountAdminBadge,
        style: theme.typography.caption?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _DialogOverlay extends StatelessWidget {
  const _DialogOverlay({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0x66000000),
        child: Center(child: child),
      ),
    );
  }
}

class SettingsUpdateControls extends StatefulWidget {
  const SettingsUpdateControls({
    super.key,
    required this.settings,
    required this.onIncludePrereleaseChanged,
    required this.onAutoDownloadChanged,
    required this.onProxyEnabledChanged,
    required this.onProxyPresetChanged,
  });

  final UpdateSettings? settings;
  final ValueChanged<bool> onIncludePrereleaseChanged;
  final ValueChanged<bool> onAutoDownloadChanged;
  final ValueChanged<bool> onProxyEnabledChanged;

  /// Persists the chosen preset proxy address, already normalized.
  final Future<void> Function(String value) onProxyPresetChanged;

  @override
  State<SettingsUpdateControls> createState() => _SettingsUpdateControlsState();
}

class _SettingsUpdateControlsState extends State<SettingsUpdateControls> {
  static const _customSelection = '';
  static const _proxySaveDelay = Duration(milliseconds: 600);

  final TextEditingController _proxyUrlController = TextEditingController();
  final FocusNode _proxyUrlFocusNode = FocusNode();
  Timer? _proxySaveTimer;
  Future<void> _proxySaveQueue = Future<void>.value();
  int _proxyEditRevision = 0;
  int? _queuedProxyRevision;
  bool _hasPendingProxyEdit = false;
  late String _proxySelection;
  String? _proxyUrlError;

  @override
  void initState() {
    super.initState();
    final proxyUrl = widget.settings?.proxyUrl;
    _proxySelection = _presetOrDefault(proxyUrl);
    _proxyUrlController.text = proxyUrl ?? '';
    _proxyUrlFocusNode.addListener(_onProxyFocusChanged);
  }

  @override
  void didUpdateWidget(covariant SettingsUpdateControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    final proxyUrl = widget.settings?.proxyUrl;
    if (proxyUrl == null ||
        proxyUrl == oldWidget.settings?.proxyUrl ||
        _hasPendingProxyEdit) {
      return;
    }
    if (_proxyUrlFocusNode.hasFocus &&
        UpdateSettingsStore.normalizeProxyUrl(_proxyUrlController.text) ==
            proxyUrl) {
      return;
    }
    if (_proxyUrlController.text != proxyUrl) {
      _proxyUrlController.text = proxyUrl;
    }
    _proxySelection = _presetOrDefault(proxyUrl);
    _proxyUrlError = null;
  }

  @override
  void dispose() {
    _proxySaveTimer?.cancel();
    if (_hasPendingProxyEdit) {
      _saveProxyDraft(showError: false, normalizeText: false);
    }
    _proxyUrlFocusNode.removeListener(_onProxyFocusChanged);
    _proxyUrlFocusNode.dispose();
    _proxyUrlController.dispose();
    super.dispose();
  }

  String _presetOrDefault(String? proxyUrl) {
    if (proxyUrl == null) return _customSelection;
    final normalized = UpdateSettingsStore.normalizeProxyUrl(proxyUrl);
    if (normalized == null ||
        !UpdateSettingsStore.presetProxyUrls.contains(normalized)) {
      return _customSelection;
    }
    return normalized;
  }

  Future<void> _onProxyPresetChanged(String value) async {
    if (value == _customSelection) {
      setState(() {
        _proxySelection = _customSelection;
        _proxyUrlError = null;
      });
      return;
    }
    _proxySaveTimer?.cancel();
    final normalized = UpdateSettingsStore.normalizeProxyUrl(value);
    if (normalized == null) return;
    final revision = ++_proxyEditRevision;
    _hasPendingProxyEdit = true;
    setState(() {
      _proxySelection = normalized;
      _proxyUrlError = null;
      _proxyUrlController.text = normalized;
    });
    await _queueProxySave(normalized, revision);
  }

  void _onProxyUrlChanged(String _) {
    _proxyEditRevision++;
    _hasPendingProxyEdit = true;
    if (_proxyUrlError != null) setState(() => _proxyUrlError = null);
    _proxySaveTimer?.cancel();
    _proxySaveTimer = Timer(_proxySaveDelay, () {
      _saveProxyDraft(showError: false, normalizeText: false);
    });
  }

  void _onProxyFocusChanged() {
    if (!_proxyUrlFocusNode.hasFocus) {
      _proxySaveTimer?.cancel();
      _saveProxyDraft(showError: true, normalizeText: true);
    }
  }

  void _onProxyUrlSubmitted(String _) {
    _proxySaveTimer?.cancel();
    _saveProxyDraft(showError: true, normalizeText: true);
  }

  void _saveProxyDraft({required bool showError, required bool normalizeText}) {
    final normalized = UpdateSettingsStore.normalizeProxyUrl(
      _proxyUrlController.text,
    );
    if (normalized == null) {
      if (showError && mounted) {
        setState(() {
          _proxyUrlError = AppLocalizations.of(context)
              .settingsPrivacyProxyInvalidUrl;
        });
      }
      return;
    }
    if (normalizeText && mounted) {
      setState(() {
        _proxyUrlError = null;
        _proxyUrlController.text = normalized;
        _proxySelection = _presetOrDefault(normalized);
      });
    }
    if (_hasPendingProxyEdit && _queuedProxyRevision != _proxyEditRevision) {
      unawaited(_queueProxySave(normalized, _proxyEditRevision));
    }
  }

  Future<void> _queueProxySave(String value, int revision) {
    _queuedProxyRevision = revision;
    final save = widget.onProxyPresetChanged;
    _proxySaveQueue = _proxySaveQueue.then((_) async {
      // Skip superseded drafts that have not started writing yet. Serializing
      // writes also prevents a slow older save from replacing a newer value.
      if (revision != _proxyEditRevision) return;
      await save(value);
      if (revision == _proxyEditRevision) _hasPendingProxyEdit = false;
    });
    return _proxySaveQueue;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final currentSettings = widget.settings;
    return Column(
      children: [
        GroupedSettingsRows(
          title: l10n.settingsGroupUpdatePreferences,
          children: [
            CardExpanderItem(
              key: const ValueKey('settings-update-prerelease'),
              icon: const Icon(FluentIcons.test_beaker),
              heading: Text(l10n.settingsAboutPrereleaseEarly),
              caption: Text(l10n.settingsAboutPrerelease),
              trailing: SettingsGlassSwitch(
                key: const ValueKey('settings-update-prerelease-toggle'),
                semanticLabel: l10n.settingsAboutPrereleaseEarly,
                value: currentSettings?.includePrerelease ?? false,
                onChanged: currentSettings == null
                    ? null
                    : widget.onIncludePrereleaseChanged,
                content: Text(
                  _toggleLabel(
                    l10n,
                    isLoading: currentSettings == null,
                    value: currentSettings?.includePrerelease ?? false,
                  ),
                ),
              ),
            ),
            CardExpanderItem(
              key: const ValueKey('settings-update-auto-download'),
              icon: const Icon(FluentIcons.cloud_download),
              heading: Text(l10n.settingsAboutAutoDownload),
              caption: Text(l10n.settingsAboutAutoDownloadCaption),
              trailing: SettingsGlassSwitch(
                key: const ValueKey('settings-update-auto-download-toggle'),
                semanticLabel: l10n.settingsAboutAutoDownload,
                value: currentSettings?.autoDownload ?? false,
                onChanged: currentSettings == null
                    ? null
                    : widget.onAutoDownloadChanged,
                content: Text(
                  _toggleLabel(
                    l10n,
                    isLoading: currentSettings == null,
                    value: currentSettings?.autoDownload ?? false,
                  ),
                ),
              ),
            ),
          ],
        ),
        GroupedSettingsRows(
          title: l10n.settingsGroupDownloadProxy,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CardExpanderItem(
                  key: const ValueKey('settings-update-proxy-enabled'),
                  icon: const Icon(FluentIcons.globe),
                  heading: Text(l10n.settingsPrivacyGitHubProxy),
                  caption: Text(l10n.settingsPrivacyGitHubProxyCaption),
                  trailing: SettingsGlassSwitch(
                    key: const ValueKey('settings-update-proxy-enabled-toggle'),
                    semanticLabel: l10n.settingsPrivacyGitHubProxy,
                    value: currentSettings?.isProxyEnabled ?? false,
                    onChanged: currentSettings == null
                        ? null
                        : widget.onProxyEnabledChanged,
                    content: Text(
                      _toggleLabel(
                        l10n,
                        isLoading: currentSettings == null,
                        value: currentSettings?.isProxyEnabled ?? false,
                      ),
                    ),
                  ),
                ),
                _AnimatedVisibility(
                  visible: currentSettings?.isProxyEnabled ?? false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Divider(),
                      CardExpanderItem(
                        key: const ValueKey('settings-update-proxy-preset'),
                        icon: const Icon(FluentIcons.plug_connected),
                        heading: Text(l10n.settingsPrivacyProxyPreset),
                        caption: Text(l10n.settingsPrivacyProxyAddress),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 360),
                              child: Clickable(
                                child: GlassDropDownButton(
                                  key: const ValueKey(
                                    'settings-update-proxy-preset-dropdown',
                                  ),
                                  title: Text(
                                    _proxySelectionLabel(l10n),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  items: [
                                    for (final url
                                        in UpdateSettingsStore.presetProxyUrls)
                                      MenuFlyoutItem(
                                        key: ValueKey('proxy-preset-$url'),
                                        text: Text(url),
                                        selected: _proxySelection == url,
                                        onPressed: () =>
                                            _onProxyPresetChanged(url),
                                      ),
                                    MenuFlyoutItem(
                                      key: const ValueKey(
                                        'proxy-preset-custom',
                                      ),
                                      text: Text(
                                        l10n.settingsPrivacyProxyPresetCustom,
                                      ),
                                      selected:
                                          _proxySelection == _customSelection,
                                      onPressed: () => _onProxyPresetChanged(
                                        _customSelection,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _AnimatedVisibility(
                        visible: _proxySelection == _customSelection,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Divider(),
                            CardExpanderItem(
                              key: const ValueKey('settings-update-proxy-url'),
                              icon: const Icon(FluentIcons.link),
                              heading: Text(l10n.settingsPrivacyProxyAddress),
                              caption: Text(
                                l10n.settingsServerAddressHttpsRequired,
                              ),
                              details: _proxyUrlError == null
                                  ? null
                                  : Padding(
                                      padding: const EdgeInsetsDirectional.only(
                                        start: 48,
                                        bottom: 8,
                                      ),
                                      child: Text(
                                        _proxyUrlError!,
                                        key: const ValueKey(
                                          'settings-update-proxy-url-error',
                                        ),
                                        style: FluentTheme.of(context)
                                            .typography
                                            .caption
                                            ?.copyWith(
                                              color: FluentTheme.of(context)
                                                  .resources
                                                  .systemFillColorCritical,
                                            ),
                                      ),
                                    ),
                              trailing: SizedBox(
                                width: 360,
                                child: SettingsGlassTextBox(
                                  inputKey: const ValueKey(
                                    'settings-update-proxy-url-input',
                                  ),
                                  controller: _proxyUrlController,
                                  focusNode: _proxyUrlFocusNode,
                                  onTapOutside: (_) =>
                                      _proxyUrlFocusNode.unfocus(),
                                  placeholder:
                                      l10n.settingsPrivacyProxyUrlPlaceholder,
                                  onChanged: _onProxyUrlChanged,
                                  onSubmitted: _onProxyUrlSubmitted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  String _proxySelectionLabel(AppLocalizations l10n) {
    if (_proxySelection == _customSelection) {
      return l10n.settingsPrivacyProxyPresetCustom;
    }
    return _proxySelection;
  }

  String _toggleLabel(
    AppLocalizations l10n, {
    required bool isLoading,
    required bool value,
  }) {
    if (isLoading) return l10n.commonLoading;
    return value ? l10n.settingsAboutOpen : l10n.settingsAboutClose;
  }
}

class _AnimatedVisibility extends StatelessWidget {
  const _AnimatedVisibility({required this.visible, required this.child});

  static const Duration _duration = Duration(milliseconds: 220);

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedSwitcher(
        duration: _duration,
        reverseDuration: _duration,
        switchInCurve: Curves.easeInOut,
        switchOutCurve: Curves.easeInOut,
        transitionBuilder: (child, animation) {
          return SizeTransition(
            sizeFactor: animation,
            alignment: Alignment.topCenter,
            child: FadeTransition(opacity: animation, child: child),
          );
        },
        child: visible
            ? KeyedSubtree(
                key: const ValueKey('settings-color-visible'),
                child: child,
              )
            : const SizedBox(
                key: ValueKey('settings-color-hidden'),
                width: double.infinity,
                height: 0,
              ),
      ),
    );
  }
}

class _HorizontalSpace extends StatelessWidget {
  final Widget child;
  const _HorizontalSpace({required this.child});

  static const double _maxWidth = 1000;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}
