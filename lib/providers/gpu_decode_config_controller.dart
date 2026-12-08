import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/datasources/remote/fly_narwhal_remote_data_source.dart';
import '../data/models/fly_narwhal/index.dart';

class GpuDecodeConfigState {
  /// Server-sourced setting; the server is the single source of truth.
  final AsyncValue<GpuDecodeConfig> config;
  final bool isSaving;
  final String? actionError;

  /// Why the last [load] failed; null when the setting was read. A failed read
  /// leaves [config] at placeholder defaults, and the UI must not show those
  /// as if the server had answered with them.
  final String? loadError;

  const GpuDecodeConfigState({
    this.config = const AsyncData(GpuDecodeConfig()),
    this.isSaving = false,
    this.actionError,
    this.loadError,
  });

  GpuDecodeConfigState copyWith({
    AsyncValue<GpuDecodeConfig>? config,
    bool? isSaving,
    String? actionError,
    String? loadError,
    bool clearActionError = false,
    bool clearLoadError = false,
  }) {
    return GpuDecodeConfigState(
      config: config ?? this.config,
      isSaving: isSaving ?? this.isSaving,
      actionError: clearActionError ? null : actionError ?? this.actionError,
      loadError: clearLoadError ? null : loadError ?? this.loadError,
    );
  }
}

/// Loads/saves the server-wide GPU decode setting (server >= 2.1.0). It is a
/// general server setting: one switch for analysis and thumbnail generation.
class GpuDecodeConfigController extends StateNotifier<GpuDecodeConfigState> {
  final FlyNarwhalRemoteDataSource _dataSource;

  GpuDecodeConfigController(this._dataSource)
      : super(const GpuDecodeConfigState());

  Future<void> load() async {
    final previous = state.config.valueOrNull;
    state = state.copyWith(
      config: previous == null
          ? const AsyncLoading<GpuDecodeConfig>()
          : const AsyncLoading<GpuDecodeConfig>()
              .copyWithPrevious(AsyncData(previous)),
      clearActionError: true,
      clearLoadError: true,
    );
    // A failed read keeps whatever was shown; the placeholder default is only
    // used when nothing was ever loaded, so the UI shows "unknown", not a
    // made-up "enabled + CPU only".
    final fallback = previous == null
        ? const AsyncLoading<GpuDecodeConfig>()
        : AsyncData(previous);
    try {
      final result = await _dataSource.getGpuDecodeConfig();
      result.when(
        success: (smart) {
          final data = smart.data;
          state = data != null
              ? state.copyWith(config: AsyncData(data), clearLoadError: true)
              : state.copyWith(
                  config: fallback,
                  loadError: smart.msg.isNotEmpty ? smart.msg : null,
                );
        },
        failure: (failure) => state = state.copyWith(
          config: fallback,
          loadError: failure.displayMessage,
        ),
      );
    } catch (_) {
      state = state.copyWith(config: fallback, loadError: '');
    }
  }

  /// Apply an edit to the local draft; nothing hits the server until [save].
  void update(GpuDecodeConfig config) {
    state = state.copyWith(config: AsyncData(config), clearActionError: true);
  }

  Future<bool> save(GpuDecodeConfig config) async {
    state = state.copyWith(isSaving: true, clearActionError: true);
    try {
      final result = await _dataSource.saveGpuDecodeConfig(
        hwAccel: config.hwAccel,
        hwAccelEnabled: config.hwAccelEnabled,
        hwAccelCpuFallback: config.hwAccelCpuFallback,
      );
      if (!mounted) return false;
      var ok = false;
      String? error;
      result.when(
        success: (smart) {
          if (smart.data != null && smart.isSuccess()) {
            ok = true;
            state = state.copyWith(config: AsyncData(smart.data!));
          } else {
            error = smart.msg;
          }
        },
        failure: (failure) => error = failure.displayMessage,
      );
      state = state.copyWith(
        isSaving: false,
        actionError: ok ? null : error,
        clearActionError: ok,
      );
      return ok;
    } catch (_) {
      if (!mounted) return false;
      state = state.copyWith(isSaving: false);
      return false;
    }
  }

  void clearActionError() {
    if (state.actionError == null) return;
    state = state.copyWith(clearActionError: true);
  }
}
