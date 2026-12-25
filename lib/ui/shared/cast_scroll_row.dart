import 'package:cached_network_image/cached_network_image.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    as cache_manager;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../data/models/movie_detail_models.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../providers/providers.dart';
import '../shared/common/scroll_row.dart';
import 'person_placeholder.dart';

class CastScrollRow extends StatelessWidget {
  final String? title;
  final List<PersonList> persons;
  final String baseUrl;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;
  final double height;
  final double itemSpacing;
  final EdgeInsetsGeometry padding;
  final ScrollController? controller;

  /// Width of a single cast item. Exposed so callers can compute the scroll
  /// offset needed to bring a given person to the leading edge.
  static const double itemWidth = 80;

  static const double defaultItemSpacing = 16;

  const CastScrollRow({
    super.key,
    required this.persons,
    required this.baseUrl,
    required this.httpHeaders,
    required this.cacheManager,
    this.title,
    this.height = 112,
    this.itemSpacing = defaultItemSpacing,
    this.padding = const EdgeInsets.symmetric(horizontal: 32),
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    if (persons.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 32, bottom: 12),
          child: Text(
            title ?? l10n.castTitle,
            style: FluentTheme.of(context).typography.subtitle?.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
        ScrollRow(
          itemCount: persons.length,
          itemBuilder: (context, index) {
            final person = persons[index];
            return _CastAvatar(
              // Index is part of the key because the same person can appear
              // multiple times (e.g. as both director and actor).
              key: ValueKey('cast-${person.personGuid}-$index'),
              person: person,
              baseUrl: baseUrl,
              httpHeaders: httpHeaders,
              cacheManager: cacheManager,
            );
          },
          height: height,
          padding: padding,
          itemSpacing: itemSpacing,
          controller: controller,
        ),
      ],
    );
  }
}

class _CastAvatar extends ConsumerStatefulWidget {
  final PersonList person;
  final String baseUrl;
  final Map<String, String>? httpHeaders;
  final cache_manager.CacheManager cacheManager;

  const _CastAvatar({
    super.key,
    required this.person,
    required this.baseUrl,
    required this.httpHeaders,
    required this.cacheManager,
  });

  @override
  ConsumerState<_CastAvatar> createState() => _CastAvatarState();
}

class _CastAvatarState extends ConsumerState<_CastAvatar> {
  bool _hovered = false;

  // Mirrors the web personJobMap (common.person.job.*): known jobs are shown
  // localized, anything else falls back to the raw job string. The raw API
  // job identifiers are lookup keys (logic) and stay untranslated.
  String? _localizedJob(AppLocalizations l10n, String job) {
    return switch (job) {
      'Director' => l10n.castRoleDirector,
      'Screenplay' || 'Writer' => l10n.castRoleWriter,
      'Producer' => l10n.castRoleProducer,
      _ => null,
    };
  }

  // Navigate to person detail page, mirroring Compose CastAvatar
  void _handleTap() {
    final personGuid = widget.person.personGuid;
    if (personGuid.isEmpty) return;
    final currentUri = GoRouterState.of(context).uri.toString();
    ref.read(navigationStackProvider.notifier).pushPath(currentUri);
    // Remember the clicked person so the originating page can scroll back
    // to it when the user returns (mirrors the Web behavior).
    ref.read(castScrollReturnTargetProvider.notifier).state =
        CastScrollReturnTarget(
      mediaPath: currentUri,
      personGuid: personGuid,
    );
    context.go('/person/$personGuid');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // The 64 px round avatar never needs the original full-size profile image;
    // let the server resize it before download/decode.
    final avatarRequestWidth =
        (64 * MediaQuery.devicePixelRatioOf(context)).round().clamp(64, 192);
    final imageUrl = _buildImageUrl(
      widget.baseUrl,
      widget.person.profilePath,
      width: avatarRequestWidth,
    );
    final nameColor = _hovered
        ? FluentTheme.of(context).accentColor
        : FluentTheme.of(context).typography.body?.color;
    final person = widget.person;
    final displayName = person.name.trim().isNotEmpty
        ? person.name
        : person.originalName.trim();
    // Web: actors show "饰 <role>", other jobs show the localized job label.
    final role = person.job == 'Actor'
        ? l10n.castCharacter(person.role)
        : _localizedJob(l10n, person.job) ?? person.job;

    return SizedBox(
      width: CastScrollRow.itemWidth,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: _handleTap,
          child: Column(
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: personPlaceholderBackgroundColor(context),
                      shape: BoxShape.circle,
                      // border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
                    ),
                    child: ClipOval(
                      child: imageUrl.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: imageUrl,
                              httpHeaders: widget.httpHeaders,
                              cacheManager: widget.cacheManager,
                              fit: BoxFit.cover,
                              placeholder: (context, url) =>
                                  const PersonPlaceholder(iconSize: 34),
                              errorWidget: (context, url, error) =>
                                  const PersonPlaceholder(iconSize: 34),
                              // The server already returns the requested width;
                              // passing the same provider avoids a second decode.
                              imageBuilder: (context, imageProvider) =>
                                  PersonAvatarImage(
                                    imageProvider: imageProvider,
                                    iconSize: 34,
                                  ),
                            )
                          : const PersonPlaceholder(iconSize: 34),
                    ),
                  ),
                  AnimatedOpacity(
                    opacity: _hovered ? 1 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1C1C1C).withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Persons without any stored name (e.g. an unscraped director)
              // only show their job line, like the web cast row.
              if (displayName.isNotEmpty) ...[
                Text(
                  displayName,
                  style: FluentTheme.of(context).typography.caption?.copyWith(
                        fontSize: 12,
                        color: nameColor,
                      ),
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
              ],
              Text(
                role,
                style: FluentTheme.of(context).typography.caption?.copyWith(
                      fontSize: 12,
                      color: FluentTheme.of(context)
                          .typography
                          .caption
                          ?.color
                          ?.withValues(alpha: 0.6),
                    ),
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _buildImageUrl(String baseUrl, String path, {required int width}) {
  if (baseUrl.isEmpty || path.isEmpty) return '';
  final normalizedBaseUrl = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;
  final separator = path.contains('?') ? '&' : '?';
  return '$normalizedBaseUrl/v/api/v1/sys/img$path${separator}w=$width';
}
