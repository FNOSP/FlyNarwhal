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

  SmartSkipConfigController(this._dataSource, {required this._getL10n})
    : super(const SmartSkipConfigState());

  Future<void> load(String userGuid) async {
    state = state.copyWith(config: const AsyncLoading(), clearLoadError: true);
    try {
      final result = await _dataSource.getSmartSkipConfig(userGuid: userGuid);
      result.when(
        success: (smart) {
          state = state.copyWith(
            config: AsyncData(smart.data ?? const SmartSkipConfig()),
            clearLoadError: true,
          );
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

  /// Fetch the server's hardware capabilities for the acceleration picker.
  Future<void> loadHardwareAcceleration() async {
    state = state.copyWith(hardwareAcceleration: const AsyncLoading());
    try {
      final result = await _dataSource.getHardwareAcceleration();
      result.when(
        success: (info) {
          state = state.copyWith(
            hardwareAcceleration: AsyncData(
              info.data ?? const HardwareAccelerationInfo(),
            ),
          );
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

  Future<bool> save(String userGuid, {SmartSkipConfig? config}) async {
    if (state.isSaving) return false;
    final current = config ?? state.config.valueOrNull;
    if (current == null) return false;
    state = state.copyWith(isSaving: true, clearSaveError: true);
    try {
      final result = await _dataSource.saveSmartSkipConfig(
        request: SaveSmartSkipConfigRequest(
          userGuid: userGuid,
          config: current,
        ),
      );
      if (!mounted) return false;
      return await result.when(
        success: (smart) {
          if (smart.isSuccess()) {
            state = state.copyWith(
              config: AsyncData(current),
              isSaving: false,
              clearSaveError: true,
            );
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
      if (!mounted) return false;
      state = state.copyWith(
        isSaving: false,
        saveError: _getL10n().smartSkipSaveConfigFailed,
      );
      return false;
    }
  }
}
