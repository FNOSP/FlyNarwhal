import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:uuid/uuid.dart';

import '../../l10n/generated/app_localizations.dart';
import 'overlay_glass.dart';
import 'window_caption.dart';
import 'g2_corner.dart';

const Duration _defaultToastDuration = Duration(seconds: 2);
const Duration _toastAnimationDuration = Duration(milliseconds: 300);

enum ToastType { success, failed, info, warning }

/// Visual style of a toast.
///
/// [ToastStyle.fluent] is the classic solid surface used by all existing
/// callers. [ToastStyle.liquidGlass] renders the toast on a maximally
/// transparent liquid glass surface so the backdrop stays visible and
/// refracted through the glass.
enum ToastStyle { fluent, liquidGlass }

/// Builds interactive custom content for a toast (for example a message with a
/// clickable action link). [dismiss] closes the toast immediately and should be
/// called by the action once the user taps it.
typedef ToastContentBuilder = Widget Function(
  BuildContext context,
  VoidCallback dismiss,
);

/// Liquid glass settings shared by liquid glass styled toasts.
///
/// Tuned for a subtly dark, smoky glass look: a faint dark backer takes the
/// edge off bright backgrounds, edge absorption darkens the rim, and Fresnel
/// highlight is restrained. The overall feel stays transparent and airy rather
/// than heavy.
const LiquidGlassSettings _liquidGlassToastSettings = LiquidGlassSettings(
  glassColor: Color.fromARGB(0, 255, 255, 255),
  thickness: 40,
  blur: 3,
  whitenStrength: 0,
  refractiveIndex: 10.0,
  lightIntensity: 0.5,
  ambientRim: 0.2,
  ambientStrength: 0.2,
  glowIntensity: 0.75,
  fresnelStrength: 0.8,
  edgeAbsorption: 0.31,
  // shadowElevation: 2.0,
  // backerColor: Color.fromARGB(5, 0, 0, 0),
);

// Build warning message based on missing FlyNarwhal config fields
String buildFlyNarwhalConfigWarning(
  AppLocalizations l10n, {
  required bool missingUrl,
  required bool missingAuthCode,
}) {
  if (missingUrl && missingAuthCode) return l10n.toastServerCredentialsRequired;
  if (missingUrl) return l10n.toastServerUrlRequired;
  return l10n.toastServerAuthCodeRequired;
}

@immutable
class ToastMessage {
  const ToastMessage({
    required this.id,
    required this.message,
    required this.type,
    required this.style,
    required this.duration,
    required this.category,
    required this.revision,
    this.contentBuilder,
  });

  final String id;
  final String message;
  final ToastType type;
  final ToastStyle style;
  final Duration duration;

  /// Optional custom content for interactive toasts. When null the toast
  /// renders plain [message] text and stays click-through.
  final ToastContentBuilder? contentBuilder;

  /// Whether this toast should receive pointer events. Plain text toasts stay
  /// click-through so they never block player controls underneath.
  bool get isInteractive => contentBuilder != null;

  /// Identity of a coalescing toast, or null when the toast never coalesces.
  ///
  /// Only callers that pass `coalesce: true` set this; a toast carrying a
  /// category for any other reason is inert and behaves like an uncategorised
  /// one (it stacks instead of replacing).
  final String? category;
  final int revision;

  ToastMessage copyWith({
    String? message,
    ToastType? type,
    ToastStyle? style,
    Duration? duration,
    int? revision,
    ToastContentBuilder? contentBuilder,
    bool clearContentBuilder = false,
  }) {
    return ToastMessage(
      id: id,
      message: message ?? this.message,
      type: type ?? this.type,
      style: style ?? this.style,
      duration: duration ?? this.duration,
      category: category,
      revision: revision ?? this.revision,
      contentBuilder: clearContentBuilder
          ? null
          : (contentBuilder ?? this.contentBuilder),
    );
  }
}

@immutable
class ToastPresentation {
  const ToastPresentation({required this.assetPath, required this.iconColor});

  final String assetPath;
  final Color iconColor;
}

extension ToastTypePresentation on ToastType {
  ToastPresentation get presentation {
    return switch (this) {
      ToastType.success => const ToastPresentation(
        assetPath: 'assets/images/toast_success.svg',
        iconColor: Color(0xFF5DC264),
      ),
      ToastType.failed => const ToastPresentation(
        assetPath: 'assets/images/toast_error.svg',
        iconColor: Color(0xFFFF7864),
      ),
      ToastType.info => const ToastPresentation(
        assetPath: 'assets/images/toast_info.svg',
        iconColor: Color(0xFF409EFF),
      ),
      ToastType.warning => const ToastPresentation(
        assetPath: 'assets/images/toast_warning.svg',
        iconColor: Color(0xFFFFAA43),
      ),
    };
  }
}

// Localized semantics label for the toast type, used as the accessibility
// prefix for the toast message.
String _toastTypeLabel(AppLocalizations l10n, ToastType type) {
  return switch (type) {
    ToastType.success => l10n.toastSuccess,
    ToastType.failed => l10n.toastError,
    ToastType.info => l10n.toastInfo,
    ToastType.warning => l10n.toastWarning,
  };
}

class ToastManager extends StateNotifier<List<ToastMessage>> {
  ToastManager({Uuid? uuid}) : _uuid = uuid ?? const Uuid(), super(const []);

  final Uuid _uuid;
  int _nextRevision = 0;

  /// Shows a toast. Set [duration] to keep longer messages on screen longer;
  /// the default is two seconds.
  ///
  /// By default every call stacks a brand-new toast under the ones already on
  /// screen, and [category] is merely a label with no effect. Pass
  /// `coalesce: true` together with a [category] for transient feedback that
  /// repeats the same slot: the repeat replaces the previous toast in place,
  /// restarts its lifetime and keeps its position in the stack instead of
  /// piling up a second bubble. Player seek and volume feedback are the only
  /// callers that need this.
  void showToast(
    String message, {
    ToastType type = ToastType.success,
    ToastStyle style = ToastStyle.fluent,
    Duration duration = _defaultToastDuration,
    String? category,
    bool coalesce = false,
    ToastContentBuilder? contentBuilder,
  }) {
    final normalizedMessage = message.trim();
    if (normalizedMessage.isEmpty) {
      return;
    }

    final normalizedDuration = duration > Duration.zero
        ? duration
        : _defaultToastDuration;
    final coalescedCategory = coalesce ? category : null;
    final existingIndex = coalescedCategory == null
        ? -1
        : state.indexWhere((toast) => toast.category == coalescedCategory);

    if (existingIndex >= 0) {
      final updatedToasts = [...state];
      updatedToasts[existingIndex] = updatedToasts[existingIndex].copyWith(
        message: normalizedMessage,
        type: type,
        style: style,
        duration: normalizedDuration,
        revision: _takeNextRevision(),
        contentBuilder: contentBuilder,
        clearContentBuilder: contentBuilder == null,
      );
      state = List.unmodifiable(updatedToasts);
      return;
    }

    state = List.unmodifiable([
      ...state,
      ToastMessage(
        id: _uuid.v4(),
        message: normalizedMessage,
        type: type,
        style: style,
        duration: normalizedDuration,
        category: coalescedCategory,
        revision: _takeNextRevision(),
        contentBuilder: contentBuilder,
      ),
    ]);
  }

  void removeToast(String id) {
    final remainingToasts = state.where((toast) => toast.id != id).toList();
    if (remainingToasts.length == state.length) {
      return;
    }
    state = List.unmodifiable(remainingToasts);
  }

  void removeCategory(String category) {
    final remainingToasts = state
        .where((toast) => toast.category != category)
        .toList();
    if (remainingToasts.length == state.length) {
      return;
    }
    state = List.unmodifiable(remainingToasts);
  }

  void clear() {
    if (state.isEmpty) {
      return;
    }
    state = const [];
  }

  int _takeNextRevision() {
    _nextRevision++;
    return _nextRevision;
  }
}

final toastManagerProvider =
    StateNotifierProvider<ToastManager, List<ToastMessage>>(
      (ref) => ToastManager(),
    );

class ToastHost extends ConsumerWidget {
  const ToastHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toastMessages = ref.watch(toastManagerProvider);
    if (toastMessages.isEmpty) {
      return const SizedBox.shrink();
    }

    // Do NOT wrap the whole host in IgnorePointer: interactive toasts (such as
    // a clickable quality suggestion) need pointer events, while plain text
    // toasts wrap only themselves in IgnorePointer to remain click-through.
    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            16,
            kWindowTitleBarHeight + 16,
            16,
            0,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maximumToastWidth = constraints.maxWidth > 480
                  ? 480.0
                  : constraints.maxWidth;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final toast in toastMessages) ...[
                    RepaintBoundary(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: maximumToastWidth,
                        ),
                        child: IgnorePointer(
                          ignoring: !toast.isInteractive,
                          child: _ToastItem(
                            key: ValueKey(toast.id),
                            toast: toast,
                            onDismiss: () => ref
                                .read(toastManagerProvider.notifier)
                                .removeToast(toast.id),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ToastItem extends StatefulWidget {
  const _ToastItem({super.key, required this.toast, required this.onDismiss});

  final ToastMessage toast;
  final VoidCallback onDismiss;

  @override
  State<_ToastItem> createState() => _ToastItemState();
}

class _ToastItemState extends State<_ToastItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  late final Animation<double> _opacityAnimation;
  late final Animation<Offset> _offsetAnimation;
  Timer? _dismissTimer;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: _toastAnimationDuration,
    );
    _opacityAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    );
    _offsetAnimation =
        Tween<Offset>(begin: const Offset(0, -0.35), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );
    _showToastForTheFirstTime();
  }

  @override
  void didUpdateWidget(covariant _ToastItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.toast.revision != widget.toast.revision) {
      _refreshToastLifetime();
    }
  }

  int _dismissalGeneration = 0;

  void _showToastForTheFirstTime() {
    _animationController.forward(from: 0);
    _scheduleDismissal();
  }

  void _refreshToastLifetime() {
    _dismissTimer?.cancel();
    _dismissalGeneration++;

    if (_animationController.status != AnimationStatus.completed) {
      _animationController.forward();
    }

    _scheduleDismissal();
  }

  void _scheduleDismissal() {
    _dismissTimer?.cancel();
    final dismissalGeneration = _dismissalGeneration;
    _dismissTimer = Timer(
      widget.toast.duration,
      () => _dismissToast(dismissalGeneration),
    );
  }

  void _dismissNow() {
    _dismissTimer?.cancel();
    _dismissalGeneration++;
    final generation = _dismissalGeneration;
    unawaited(_dismissToast(generation));
  }

  Future<void> _dismissToast(int dismissalGeneration) async {
    try {
      await _animationController.reverse();
    } on TickerCanceled {
      return;
    }

    if (mounted && dismissalGeneration == _dismissalGeneration) {
      widget.onDismiss();
    }
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final presentation = widget.toast.type.presentation;
    final l10n = AppLocalizations.of(context);

    final Widget body =
        widget.toast.style == ToastStyle.liquidGlass || OverlayGlass.of(context)
        ? _buildLiquidGlassBody(presentation)
        : _buildFluentBody(presentation);

    final content = Semantics(
      liveRegion: true,
      label:
          '${_toastTypeLabel(l10n, widget.toast.type)}：${widget.toast.message}',
      child: SlideTransition(
        position: _offsetAnimation,
        child: FadeTransition(opacity: _opacityAnimation, child: body),
      ),
    );

    if (!widget.toast.isInteractive) {
      return content;
    }

    // Pause auto-dismiss while the pointer hovers an interactive toast so a
    // user moving towards the action link never loses it mid-click.
    return MouseRegion(
      onEnter: (_) => _dismissTimer?.cancel(),
      onExit: (_) => _scheduleDismissal(),
      child: content,
    );
  }

  Widget _buildFluentBody(ToastPresentation presentation) {
    final isDarkTheme = FluentTheme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDarkTheme
        ? const Color(0xFF414249)
        : const Color(0xFFFFFFFF);
    final borderColor = isDarkTheme
        ? const Color(0xFF565860)
        : const Color(0xFFE5E6EB);
    final textColor = isDarkTheme
        ? const Color(0xFFF5F5F6)
        : const Color(0xFF1D2129);

    return Container(
      constraints: const BoxConstraints(minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: g2Decoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: borderColor),
        shadows: const [
          BoxShadow(
            color: Color(0x2E000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: _buildToastContent(presentation, textColor),
    );
  }

  Widget _buildLiquidGlassBody(ToastPresentation presentation) {
    final isDarkTheme = FluentTheme.of(context).brightness == Brightness.dark;
    final textColor = isDarkTheme ? Colors.white : Colors.black;

    if (OverlayGlass.of(context)) {
      return ToastGlass(
        child: _buildToastContent(presentation, textColor, compactGlass: true),
      );
    }

    return GlassContainer(
      useOwnLayer: true,
      settings: _liquidGlassToastSettings,
      shape: const LiquidRoundedSuperellipse(borderRadius: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      quality: GlassQuality.standard,
      child: _buildToastContent(presentation, textColor),
    );
  }

  Widget _buildToastContent(
    ToastPresentation presentation,
    Color textColor, {
    bool compactGlass = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ExcludeSemantics(
          child: SvgPicture.asset(
            presentation.assetPath,
            width: compactGlass ? 18 : 16,
            height: compactGlass ? 18 : 16,
            colorFilter: ColorFilter.mode(
              presentation.iconColor,
              BlendMode.srcIn,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: widget.toast.contentBuilder != null
              ? DefaultTextStyle.merge(
                  style: TextStyle(
                    color: textColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: compactGlass ? 20 / 14 : 1.4,
                  ),
                  child: widget.toast.contentBuilder!(context, _dismissNow),
                )
              : Text(
                  widget.toast.message,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: compactGlass ? 20 / 14 : 1,
                  ),
                ),
        ),
      ],
    );
  }
}
