import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/generated/app_localizations.dart';

import '../data/datasources/remote/fly_narwhal_remote_data_source.dart';
import '../data/models/fly_narwhal/index.dart';

class SmartSkipConfigState {
  /// Server-sourced config (defaults when the user has no saved row).
  /// The server is the single source of truth; the client keeps no local copy.
  final AsyncValue<SmartSkipConfig> config;

  /// Hardware decoders the server reports as usable; drives the accel picker.
  final AsyncValue<HardwareAccelerationInfo> hardwareAcceleration;
  final bool isSaving;
  final String? loadError;
  final String? saveError;

  const SmartSkipConfigState({
    this.config = const AsyncData(SmartSkipConfig()),
    this.hardwareAcceleration = const AsyncLoading(),
    this.isSaving = false,
    this.loadError,
    this.saveError,
  });

  SmartSkipConfigState copyWith({
    AsyncValue<SmartSkipConfig>? config,
    AsyncValue<HardwareAccelerationInfo>? hardwareAcceleration,
    bool? isSaving,
    String? loadError,
    bool clearLoadError = false,
    String? saveError,
    bool clearSaveError = false,
  }) {
    return SmartSkipConfigState(
      config: config ?? this.config,
      hardwareAcceleration: hardwareAcceleration ?? this.hardwareAcceleration,
      isSaving: isSaving ?? this.isSaving,
      loadError: clearLoadError ? null : loadError ?? this.loadError,
      saveError: clearSaveError ? null : saveError ?? this.saveError,
    );
  }
}

/// Loads/saves the per-user smart skip config on the fly-narwhal server.
class SmartSkipConfigController extends StateNotifier<SmartSkipConfigState> {
  final FlyNarwhalRemoteDataSource _dataSource;
  final AppLocalizations Function() _getL10n;

  SmartSkipConfigController(this._dataSource,
      {required AppLocalizations Function() getL10n})
      : _getL10n = getL10n,
        super(const SmartSkipConfigState());

  Future<void> load(String userGuid) async {
    state = state.copyWith(config: const AsyncLoading(), clearLoadError: true);
    try {
      final result =
          await _dataSource.getSmartSkipConfig(userGuid: userGuid);
      result.when(
        success: (smart) {
          state = state.copyWith(
            config: AsyncData(smart.data ?? const SmartSkipConfig()),
            clearLoadError: true,
          );
          _normalizeGpuSelection();
        },
        failure: (failure) {
          // Degrade to defaults so the screen stays usable offline; saving
          // stays disabled while the server is unreachable.
          state = state.copyWith(
            config: const AsyncData(SmartSkipConfig()),
            loadError: failure.displayMessage,
          );
        },
      );
    } catch (_) {
      state = state.copyWith(
        config: const AsyncData(SmartSkipConfig()),
        loadError: _getL10n().smartSkipLoadConfigFailed,
      );
    }
  }

  /// Apply an edit to the local draft; nothing hits the server until [save].
  void update(SmartSkipConfig config) {
    state = state.copyWith(config: AsyncData(config), clearSaveError: true);
  }

  /// Replace the legacy "auto" selection (and a GPU that is no longer present)
  /// with the concrete GPU the server resolved as the best default, which puts
  /// the discrete card first. The dropdown only lists real device names.
  void _normalizeGpuSelection() {
    final info = state.hardwareAcceleration.valueOrNull;
    final config = state.config.valueOrNull;
    if (info == null || config == null) return;
    final ids = info.devices.map((device) => device.id).toSet();
    final resolved = info.resolvedGpu;
    final needsPick =
        config.hwAccel == 'auto' || !ids.contains(config.hwAccel);
    if (needsPick && resolved != 'none' && ids.contains(resolved)) {
      state = state.copyWith(
        config: AsyncData(config.copyWith(hwAccel: resolved)),
      );
    }
  }

  /// Fetch the server's hardware capabilities for the acceleration picker.
  Future<void> loadHardwareAcceleration() async {
    state = state.copyWith(hardwareAcceleration: const AsyncLoading());
    try {
      final result = await _dataSource.getHardwareAcceleration();
      result.when(
        success: (info) {
          state = state.copyWith(
            hardwareAcceleration:
                AsyncData(info.data ?? const HardwareAccelerationInfo()),
          );
          _normalizeGpuSelection();
        },
        failure: (failure) {
          state = state.copyWith(
            hardwareAcceleration: AsyncError(failure, StackTrace.current),
          );
        },
      );
    } catch (error, stackTrace) {
      state = state.copyWith(
        hardwareAcceleration: AsyncError(error, stackTrace),
      );
    }
  }

  Future<bool> save(String userGuid) async {
    _normalizeGpuSelection();
    final current = state.config.valueOrNull;
    if (current == null) return false;
    state = state.copyWith(isSaving: true, clearSaveError: true);
    try {
      final result = await _dataSource.saveSmartSkipConfig(
        request: SaveSmartSkipConfigRequest(userGuid: userGuid, config: current),
      );
      return result.when(
        success: (smart) {
          if (smart.isSuccess()) {
            state = state.copyWith(isSaving: false, clearSaveError: true);
            return true;
          }
          state = state.copyWith(isSaving: false, saveError: smart.msg);
          return false;
        },
        failure: (failure) {
          state = state.copyWith(
            isSaving: false,
            saveError: failure.displayMessage,
          );
          return false;
        },
      );
    } catch (_) {
      state = state.copyWith(isSaving: false, saveError: _getL10n().smartSkipSaveConfigFailed);
      return false;
    }
  }
}
