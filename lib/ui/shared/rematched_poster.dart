import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/global_refresh.dart';
import '../../l10n/generated/app_localizations.dart';
import 'g2_corner.dart';

/// Temporary card state; explicit refresh discards it, including offscreen cards.
final rematchedPosterProvider = StateProvider.autoDispose.family<bool, String>((
  ref,
  guid,
) {
  KeepAliveLink? retained;
  ref.onCancel(() {
    if (ref.controller.state) retained ??= ref.keepAlive();
  });
  ref.listen(currentGlobalRefreshRequestProvider, (_, request) {
    if (request != null && request.metadata == null) {
      ref.controller.state = false;
      retained?.close();
      retained = null;
    }
  });
  return false;
});

/// Retains the original card until the user refreshes, blocking stale actions.
class RematchedPoster extends ConsumerWidget {
  const RematchedPoster({
    super.key,
    required this.guid,
    required this.coverHeight,
    required this.child,
    this.radius = 14,
  });
  final String? guid;
  final double? coverHeight;
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final frozen = guid != null && ref.watch(rematchedPosterProvider(guid!));
    if (!frozen) return child;
    final l = AppLocalizations.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.forbidden,
      child: ExcludeFocus(
        child: AbsorbPointer(
          child: Stack(
            children: [
              child,
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: coverHeight,
                bottom: coverHeight == null ? 0 : null,
                child: Container(
                  key: ValueKey('rematched-poster-$guid'),
                  alignment: Alignment.center,
                  decoration: g2Decoration(
                    color: const Color(0x99000000),
                    borderRadius: BorderRadius.circular(radius),
                  ),
                  child: Text(
                    '${l.posterRematched}\n${l.posterRefreshToView}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
