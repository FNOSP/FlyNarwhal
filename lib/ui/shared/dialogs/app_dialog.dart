import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:fly_narwhal/ui/shared/overlay_glass.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:fly_narwhal/ui/shared/app_button.dart';
import '../g2_corner.dart';

// Colors sampled from the reference web app (飞牛影视, Semi Design dark theme).
// The web app only ships a dark theme, so dark keeps the sampled palette and
// light derives an equivalent neutral palette from the same alpha ramps.

// Dark-only pieces reused by dialogs that replicate the web app's dark-only
// surfaces (e.g. file media info).
const appDialogDarkSurfaceColor = Color(0xFF202021);
const appDialogDarkSecondaryBorderColor = Color(0x1AFFFFFF);

const appDialogBarrierColor = Color(0xB3101011);

// Text on the filled primary/danger buttons — white in both themes.
const appDialogOnAccentTextColor = Color(0xFFFFFFFF);

const _defaultDialogConstraints = BoxConstraints(
  minWidth: 420,
  maxWidth: 460,
  maxHeight: 720,
);

class _AppDialogPalette {
  const _AppDialogPalette({
    required this.surface,
    required this.text,
    required this.secondaryText,
    required this.secondaryBorder,
    required this.secondaryHover,
    required this.secondaryPressed,
  });

  static const dark = _AppDialogPalette(
    surface: appDialogDarkSurfaceColor,
    text: Color(0xFFFFFFFF),
    secondaryText: Color(0xCCFFFFFF),
    secondaryBorder: appDialogDarkSecondaryBorderColor,
    secondaryHover: Color(0x0AFFFFFF),
    secondaryPressed: Color(0x17FFFFFF),
  );

  static const light = _AppDialogPalette(
    surface: Color(0xFFFFFFFF),
    text: Color(0xFF1F1F1F),
    secondaryText: Color(0xCC000000),
    secondaryBorder: Color(0x1A000000),
    secondaryHover: Color(0x0A000000),
    secondaryPressed: Color(0x17000000),
  );

  final Color surface;
  final Color text;
  final Color secondaryText;
  final Color secondaryBorder;
  final Color secondaryHover;
  final Color secondaryPressed;
}

// Primary — normal/confirmation dialogs (blue).
const appDialogPrimaryColor = Color(0xFF0066FF);
const appDialogPrimaryHoverColor = Color(0xFF3388FF);
const appDialogPrimaryPressedColor = Color(0xFF0054DB);

// Danger dialogs (red).
const appDialogDangerColor = Color(0xFFDB382C);
const appDialogDangerHoverColor = Color(0xFFE56C5E);
const appDialogDangerPressedColor = Color(0xFFBA312C);

/// Semantic role of a dialog action, independent of how it is rendered.
///
/// The slot a button occupies decides its form (filled / outlined / text);
/// this decides its colour. The primary slot is filled and the secondary and
/// tertiary slots are outlined/text — each rendered in either the neutral
/// accent or the destructive red.
enum AppDialogButtonType {
  /// Accent-coloured (blue) confirm action.
  primary,

  /// Default neutral action.
  neutral,

  /// Destructive action, coloured red in every slot.
  danger,
}

enum AppDialogType { confirmation, danger }

/// The web app's `Modal.error` icon (Semi Design `alert_circle`), rendered as
/// the default title icon of a [AppDialogType.danger] dialog so a destructive
/// prompt reads as one without every caller passing a [titleIcon] of its own.
class _DangerAlertIcon extends StatelessWidget {
  const _DangerAlertIcon({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/icons/semi/alert_circle.svg',
      width: size,
      height: size,
      colorFilter: const ColorFilter.mode(
        appDialogDangerColor,
        BlendMode.srcIn,
      ),
    );
  }
}

class AppDialog<T> extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    required this.content,
    this.type = AppDialogType.confirmation,
    this.primaryButtonText,
    this.secondaryButtonText,
    this.tertiaryButtonText,
    this.primaryButtonType,
    this.secondaryButtonType,
    this.tertiaryButtonType,
    this.primaryEnabled = true,
    this.secondaryEnabled = true,
    this.tertiaryEnabled = true,
    this.closeEnabled = true,
    this.primaryKey,
    this.secondaryKey,
    this.tertiaryKey,
    this.closeKey,
    this.onPrimaryPressed,
    this.onSecondaryPressed,
    this.onTertiaryPressed,
    this.primaryResult,
    this.secondaryResult,
    this.tertiaryResult,
    this.constraints = _defaultDialogConstraints,
    this.titleIcon,
    this.onClose,
    this.autoDismiss = false,
    this.tertiaryKeepsOpen = false,
    this.actionLeading,
    this.responsiveActions = false,
  });

  final String title;
  final Widget content;
  final AppDialogType type;
  final String? primaryButtonText;
  final String? secondaryButtonText;
  final String? tertiaryButtonText;

  /// Per-button appearance override. Defaults to the slot's natural colour:
  /// [AppDialogButtonType.primary] for the primary slot and
  /// [AppDialogButtonType.neutral] for secondary/tertiary. Pass
  /// [AppDialogButtonType.danger] to render any slot in the destructive red,
  /// e.g. a filled red primary or a red-outlined secondary.
  final AppDialogButtonType? primaryButtonType;
  final AppDialogButtonType? secondaryButtonType;
  final AppDialogButtonType? tertiaryButtonType;

  /// Whether the primary action accepts input.
  final bool primaryEnabled;

  /// Whether the secondary action accepts input.
  final bool secondaryEnabled;

  /// Whether the tertiary action and close control accept input.
  final bool tertiaryEnabled;
  final bool closeEnabled;

  final Key? primaryKey;
  final Key? secondaryKey;
  final Key? tertiaryKey;
  final Key? closeKey;

  final FutureOr<void> Function()? onPrimaryPressed;
  final FutureOr<void> Function()? onSecondaryPressed;
  final FutureOr<void> Function()? onTertiaryPressed;
  final T? primaryResult;
  final T? secondaryResult;
  final T? tertiaryResult;
  final BoxConstraints constraints;
  final Widget? titleIcon;

  /// Optional control pinned to the leading side of the action row.
  final Widget? actionLeading;

  /// Wraps the three actions on narrow windows.
  final bool responsiveActions;

  /// When non-null, renders a close button on the title's trailing edge.
  final FutureOr<void> Function()? onClose;

  /// When true, each action button (primary/secondary/tertiary) and the close
  /// button wait for its optional callback to finish, then close the dialog
  /// using AppDialog's own internal context (never a caller page context).
  ///
  /// When false (default), buttons only run their callback and leave closing to
  /// the caller — the historical behavior, kept for stateful dialogs whose
  /// buttons must keep the dialog open while an async step runs.
  final bool autoDismiss;

  /// With [autoDismiss], the tertiary action runs its callback but leaves the
  /// dialog open — for dialogs whose tertiary action starts a process the
  /// dialog keeps showing (e.g. a manual scan trigger).
  final bool tertiaryKeepsOpen;

  @override
  Widget build(BuildContext context) {
    final palette = FluentTheme.of(context).brightness == Brightness.dark
        ? _AppDialogPalette.dark
        : _AppDialogPalette.light;
    // tertiary 通常为附加/破坏性操作(如「删除」),靠左;
    // secondary(取消)+ primary(确定)为常规确认操作,靠右。
    // The dialog-level [type] keeps its historical meaning: it colours the
    // primary button unless a per-button type is given.
    final primaryType =
        primaryButtonType ??
        (type == AppDialogType.danger
            ? AppDialogButtonType.danger
            : AppDialogButtonType.primary);
    final tertiary = _visible(tertiaryButtonText)
        ? _secondary(
            context,
            palette,
            tertiaryButtonText!,
            onTertiaryPressed,
            tertiaryResult,
            'tertiary',
            colorType: tertiaryButtonType ?? AppDialogButtonType.neutral,
            keepsOpen: tertiaryKeepsOpen,
          )
        : null;
    final secondary = _visible(secondaryButtonText)
        ? _secondary(
            context,
            palette,
            secondaryButtonText!,
            onSecondaryPressed,
            secondaryResult,
            'secondary',
            colorType: secondaryButtonType ?? AppDialogButtonType.neutral,
          )
        : null;
    final primary = _visible(primaryButtonText)
        ? _primary(
            context,
            primaryButtonText!,
            onPrimaryPressed,
            primaryResult,
            primaryType,
          )
        : null;

    final hasActions = tertiary != null || secondary != null || primary != null;

    // A danger dialog defaults to the alert-circle icon; an explicit
    // [titleIcon] always wins, including when a caller needs no icon at all.
    final effectiveTitleIcon =
        titleIcon ??
        (type == AppDialogType.danger
            ? const _DangerAlertIcon(size: 20)
            : null);

    final compact =
        OverlayGlass.of(context) &&
        constraints == _defaultDialogConstraints &&
        content is Text &&
        actionLeading == null &&
        tertiary == null &&
        hasActions;
    return ContentDialog(
      constraints: compact
          ? constraints.copyWith(minWidth: 0, maxWidth: 380)
          : constraints,
      style: ContentDialogThemeData(
        decoration: g2Decoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(24),
          shadows: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 24,
              spreadRadius: 2,
            ),
          ],
        ),
        barrierColor: appDialogBarrierColor,
        // The actions row supplies the bottom 24px margin when present;
        // without actions, keep the same 24px margin on all four sides.
        padding: EdgeInsets.fromLTRB(24, 24, 24, hasActions ? 0 : 24),
        titlePadding: EdgeInsets.only(bottom: compact ? 10 : 24),
        bodyPadding: EdgeInsets.zero,
        actionsSpacing: 12,
        actionsDecoration: const BoxDecoration(color: Colors.transparent),
        actionsPadding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
        titleStyle: TextStyle(
          fontSize: 18,
          height: 24 / 18,
          fontWeight: FontWeight.w600,
          color: palette.text,
        ),
        bodyStyle: TextStyle(
          fontSize: 14,
          height: 20 / 14,
          color: palette.text,
        ),
      ),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (effectiveTitleIcon != null) ...[
            effectiveTitleIcon,
            const SizedBox(width: 12),
          ],
          Expanded(child: Text(title)),
          if (onClose != null)
            AppIconButton(
              key: closeKey ?? const ValueKey('app-dialog-close'),
              icon: Icon(
                FluentIcons.chrome_close,
                size: 16,
                color: palette.text,
              ),
              onPressed: closeEnabled
                  ? () => _invoke(context, onClose, null)
                  : null,
            ),
        ],
      ),
      content: DefaultTextStyle.merge(
        style: TextStyle(color: compact ? palette.secondaryText : palette.text),
        child: content,
      ),
      actions: hasActions
          ? [
              if (compact && secondary != null && primary != null)
                OverflowBar(
                  spacing: 10,
                  overflowSpacing: 8,
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  children: [secondary, primary],
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (responsiveActions &&
                        constraints.maxWidth < 520 &&
                        tertiary != null &&
                        secondary != null &&
                        primary != null) {
                      return Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        children: [tertiary, secondary, primary],
                      );
                    }
                    return Row(
                      children: [
                        ?actionLeading,
                        ?tertiary,
                        const Spacer(),
                        ?secondary,
                        if (secondary != null && primary != null)
                          const SizedBox(width: 12),
                        ?primary,
                      ],
                    );
                  },
                ),
            ]
          : null,
    ).withOverlayGlass();
  }

  Widget _primary(
    BuildContext context,
    String text,
    FutureOr<void> Function()? callback,
    T? result,
    AppDialogButtonType colorType,
  ) {
    final painting = OverlayGlass.paletteOf(context);
    final glass = painting != null;
    final isDanger = colorType == AppDialogButtonType.danger;
    final accent = glass && !isDanger;
    final base = accent
        ? painting.accent
        : isDanger
        ? appDialogDangerColor
        : appDialogPrimaryColor;
    final hover = accent
        ? Color.lerp(base, Colors.white, .18)!
        : isDanger
        ? appDialogDangerHoverColor
        : appDialogPrimaryHoverColor;
    final pressed = accent
        ? Color.lerp(base, Colors.black, .14)!
        : isDanger
        ? appDialogDangerPressedColor
        : appDialogPrimaryPressedColor;

    return AppFilledButton(
      key: primaryKey ?? const ValueKey('app-dialog-primary'),
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return glass
                ? base.withValues(alpha: .38)
                : (FluentTheme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF39393A)
                      : const Color(0xFFE5E5E5));
          }
          if (states.contains(WidgetState.pressed)) return pressed;
          if (states.contains(WidgetState.hovered)) return hover;
          return base;
        }),
        foregroundColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.disabled)) {
            return FluentTheme.of(context).brightness == Brightness.dark
                ? const Color(0x66FFFFFF)
                : const Color(0x66000000);
          }
          return accent
              ? _AppDialogPalette.light.text
              : appDialogOnAccentTextColor;
        }),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        shape: WidgetStatePropertyAll(
          RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(glass ? 18 : 8),
          ),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16),
        ),
      ),
      onPressed: primaryEnabled
          ? () => _invoke(context, callback, result)
          : null,
      child: _label(text),
    );
  }

  Widget _secondary(
    BuildContext context,
    _AppDialogPalette palette,
    String text,
    FutureOr<void> Function()? callback,
    T? result,
    String name, {
    required AppDialogButtonType colorType,
    bool keepsOpen = false,
  }) {
    final isDanger = colorType == AppDialogButtonType.danger;
    final glass = OverlayGlass.of(context);
    // Danger secondary keeps a transparent fill: only the text and border
    // turn red, matching the web's "移除并删除文件".
    final foreground = isDanger ? appDialogDangerColor : palette.secondaryText;
    final border = isDanger ? appDialogDangerColor : palette.secondaryBorder;

    return AppButton(
      key:
          (name == 'tertiary' ? tertiaryKey : secondaryKey) ??
          ValueKey('app-dialog-$name'),
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (isDanger) {
            if (states.contains(WidgetState.pressed)) {
              return appDialogDangerColor.withValues(alpha: 0.17);
            }
            if (states.contains(WidgetState.hovered)) {
              return appDialogDangerColor.withValues(alpha: 0.10);
            }
            return Colors.transparent;
          }
          if (glass) {
            final alpha = states.contains(WidgetState.disabled)
                ? .04
                : states.contains(WidgetState.pressed)
                ? .08
                : states.contains(WidgetState.hovered)
                ? .19
                : .11;
            return palette.text.withValues(alpha: alpha);
          }
          if (states.contains(WidgetState.pressed)) {
            return palette.secondaryPressed;
          }
          if (states.contains(WidgetState.hovered)) {
            return palette.secondaryHover;
          }
          return Colors.transparent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith<Color>(
          (states) => states.contains(WidgetState.disabled)
              ? foreground.withValues(alpha: .4)
              : foreground,
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        shape: WidgetStatePropertyAll(
          RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(glass ? 18 : 8),
            side: glass && !isDanger
                ? BorderSide.none
                : BorderSide(color: border),
          ),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16),
        ),
      ),
      onPressed: (name == 'tertiary' ? tertiaryEnabled : secondaryEnabled)
          ? () => _invoke(context, callback, result, keepsOpen)
          : null,
      child: _label(text),
    );
  }

  Widget _label(String text) => ConstrainedBox(
    // Buttons are content-sized but never narrower than the reference
    // (88px total = 56px label + 16px padding each side).
    constraints: const BoxConstraints(minWidth: 56),
    child: SizedBox(
      height: 36,
      child: Align(
        alignment: Alignment.center,
        widthFactor: 1.0,
        child: Text(text),
      ),
    ),
  );

  Future<void> _invoke(
    BuildContext context,
    FutureOr<void> Function()? callback,
    T? result, [
    bool keepsOpen = false,
  ]) async {
    if (callback != null) {
      await Future<void>.sync(callback);
    }
    if ((autoDismiss && !keepsOpen) || callback == null) {
      if (context.mounted) {
        Navigator.of(context).pop(result);
      }
    }
  }

  bool _visible(String? text) => text != null && text.trim().isNotEmpty;
}

/// A shared dialog button for custom layouts, using the same theme as [AppDialog].
class AppDialogActionButton extends StatelessWidget {
  const AppDialogActionButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.filled = false,
    this.type = AppDialogButtonType.neutral,
  });

  final String text;
  final FutureOr<void> Function()? onPressed;
  final bool filled;
  final AppDialogButtonType type;

  @override
  Widget build(BuildContext context) {
    final dialog = AppDialog<void>(
      title: '',
      content: const SizedBox.shrink(),
      primaryEnabled: onPressed != null,
      secondaryEnabled: onPressed != null,
    );
    if (filled) return dialog._primary(context, text, onPressed, null, type);
    final palette = FluentTheme.of(context).brightness == Brightness.dark
        ? _AppDialogPalette.dark
        : _AppDialogPalette.light;
    return dialog._secondary(
      context,
      palette,
      text,
      onPressed,
      null,
      'secondary',
      colorType: type,
    );
  }
}

/// A dialog with arbitrary content and the standard three action slots.
///
/// Example: `AppContentDialog(title: 'Files', content: fileList, primaryButtonText: 'Save', onPrimaryPressed: save)`.
/// Set [autoDismiss] only when callbacks should close the route after completion.
class AppContentDialog<T> extends AppDialog<T> {
  const AppContentDialog({
    super.key,
    required super.title,
    required super.content,
    super.constraints,
    super.type,
    super.titleIcon,
    super.onClose,
    super.closeEnabled,
    super.closeKey,
    super.primaryButtonText,
    super.secondaryButtonText,
    super.tertiaryButtonText,
    super.primaryButtonType,
    super.secondaryButtonType,
    super.tertiaryButtonType,
    super.primaryEnabled,
    super.secondaryEnabled,
    super.tertiaryEnabled,
    super.primaryKey,
    super.secondaryKey,
    super.tertiaryKey,
    super.onPrimaryPressed,
    super.onSecondaryPressed,
    super.onTertiaryPressed,
    super.primaryResult,
    super.secondaryResult,
    super.tertiaryResult,
    super.autoDismiss,
    super.tertiaryKeepsOpen,
    super.actionLeading,
    super.responsiveActions = true,
  });
}

/// Opens [AppContentDialog] with arbitrary content and standard action slots.
Future<T?> showAppContentDialog<T>({
  required BuildContext context,
  required String title,
  required Widget content,
  BoxConstraints constraints = _defaultDialogConstraints,
  String? primaryButtonText,
  String? secondaryButtonText,
  String? tertiaryButtonText,
  AppDialogButtonType? primaryButtonType,
  AppDialogButtonType? secondaryButtonType,
  AppDialogButtonType? tertiaryButtonType,
  bool primaryEnabled = true,
  bool secondaryEnabled = true,
  bool tertiaryEnabled = true,
  FutureOr<void> Function()? onPrimaryPressed,
  FutureOr<void> Function()? onSecondaryPressed,
  FutureOr<void> Function()? onTertiaryPressed,
  FutureOr<void> Function()? onClose,
  T? primaryResult,
  T? secondaryResult,
  T? tertiaryResult,
  bool barrierDismissible = true,
  bool autoDismiss = false,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  builder: (_) => AppContentDialog<T>(
    title: title,
    content: content,
    constraints: constraints,
    primaryButtonText: primaryButtonText,
    secondaryButtonText: secondaryButtonText,
    tertiaryButtonText: tertiaryButtonText,
    primaryButtonType: primaryButtonType,
    secondaryButtonType: secondaryButtonType,
    tertiaryButtonType: tertiaryButtonType,
    primaryEnabled: primaryEnabled,
    secondaryEnabled: secondaryEnabled,
    tertiaryEnabled: tertiaryEnabled,
    onPrimaryPressed: onPrimaryPressed,
    onSecondaryPressed: onSecondaryPressed,
    onTertiaryPressed: onTertiaryPressed,
    onClose: onClose,
    primaryResult: primaryResult,
    secondaryResult: secondaryResult,
    tertiaryResult: tertiaryResult,
    autoDismiss: autoDismiss,
  ),
);

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required String title,
  required Widget content,
  AppDialogType type = AppDialogType.confirmation,
  String? primaryButtonText,
  String? secondaryButtonText,
  String? tertiaryButtonText,
  AppDialogButtonType? primaryButtonType,
  AppDialogButtonType? secondaryButtonType,
  AppDialogButtonType? tertiaryButtonType,
  FutureOr<void> Function()? onPrimaryPressed,
  FutureOr<void> Function()? onSecondaryPressed,
  FutureOr<void> Function()? onTertiaryPressed,
  T? primaryResult,
  T? secondaryResult,
  T? tertiaryResult,
  bool barrierDismissible = true,
  BoxConstraints constraints = _defaultDialogConstraints,
  Widget? titleIcon,
  FutureOr<void> Function()? onClose,
  bool autoDismiss = false,
  bool tertiaryKeepsOpen = false,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (_) => AppDialog<T>(
      title: title,
      content: content,
      type: type,
      primaryButtonText: primaryButtonText,
      secondaryButtonText: secondaryButtonText,
      tertiaryButtonText: tertiaryButtonText,
      primaryButtonType: primaryButtonType,
      secondaryButtonType: secondaryButtonType,
      tertiaryButtonType: tertiaryButtonType,
      onPrimaryPressed: onPrimaryPressed,
      onSecondaryPressed: onSecondaryPressed,
      onTertiaryPressed: onTertiaryPressed,
      primaryResult: primaryResult,
      secondaryResult: secondaryResult,
      tertiaryResult: tertiaryResult,
      constraints: constraints,
      titleIcon: titleIcon,
      onClose: onClose,
      autoDismiss: autoDismiss,
      tertiaryKeepsOpen: tertiaryKeepsOpen,
    ),
  );
}
