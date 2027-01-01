import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../shared/g2_corner.dart';

const int _maximumReleaseNotesLength = 256 * 1024;

typedef UpdateExternalLinkOpener = Future<bool> Function(Uri uri);
typedef UpdateLinkFailureCallback = void Function(Uri uri);

/// Renders untrusted release notes without loading remote embedded content.
class UpdateMarkdownView extends StatelessWidget {
  const UpdateMarkdownView({
    super.key,
    required this.markdown,
    required this.releaseUrl,
    this.onOpenLink,
    this.onOpenLinkFailed,
  });

  final String markdown;
  final Uri releaseUrl;
  final UpdateExternalLinkOpener? onOpenLink;
  final UpdateLinkFailureCallback? onOpenLinkFailed;

  @override
  Widget build(BuildContext context) {
    final normalizedMarkdown = _normalizeMarkdown(markdown, context);
    if (normalizedMarkdown.trim().isEmpty) {
      return SelectableText(
        AppLocalizations.of(context).updateMarkdownEmpty,
        key: const ValueKey('update-markdown-empty'),
      );
    }

    final scrollController = ScrollController();
    return SizedBox(
      key: const ValueKey('update-markdown'),
      height: 290,
      child: Scrollbar(
        key: const ValueKey('update-markdown-scrollbar'),
        controller: scrollController,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: scrollController,
          primary: false,
          padding: const EdgeInsets.only(right: 12),
          child: SelectionArea(
            child: MarkdownBody(
              data: normalizedMarkdown,
              selectable: true,
              softLineBreak: true,
              sizedImageBuilder: (configuration) => _RemoteImagePlaceholder(
                altText: configuration.alt ??
                    AppLocalizations.of(context).updateMarkdownRemoteImageAlt,
              ),
              onTapLink: (text, href, title) => _openLink(href),
              styleSheet: _buildStyleSheet(context),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openLink(String? href) async {
    final uri = Uri.tryParse(href ?? '');
    if (!_isSafeExternalUri(uri)) {
      return;
    }
    final opener = onOpenLink ?? _launchExternalLink;
    try {
      final opened = await opener(uri!);
      if (!opened) {
        onOpenLinkFailed?.call(uri);
      }
    } catch (_) {
      onOpenLinkFailed?.call(uri!);
    }
  }

  MarkdownStyleSheet _buildStyleSheet(BuildContext context) {
    final theme = FluentTheme.of(context);
    final bodyStyle = theme.typography.body?.copyWith(fontSize: 16);
    // The package default paints blockquotes/code blocks with a fixed light
    // blue/card background, which is unreadable under the dark theme; derive
    // both from the fluent palette instead.
    final quoteSurface = theme.brightness == Brightness.dark
        ? theme.resources.cardBackgroundFillColorSecondary
        : theme.resources.cardBackgroundFillColorDefault;
    // Headings omitted from MarkdownStyleSheet fall back to Material's
    // textTheme, whose dark heading colors are unreadable on dark surfaces.
    final headingColor =
        bodyStyle?.color ?? theme.resources.textFillColorPrimary;
    final headingStyle = bodyStyle?.copyWith(
      color: headingColor,
      fontWeight: FontWeight.w600,
    );
    const headingPadding = EdgeInsets.only(top: 12, bottom: 4);
    return MarkdownStyleSheet(
      p: bodyStyle,
      h1: headingStyle?.copyWith(fontSize: 22),
      h1Padding: headingPadding,
      h2: headingStyle?.copyWith(fontSize: 20),
      h2Padding: headingPadding,
      h3: headingStyle?.copyWith(fontSize: 16),
      h3Padding: headingPadding,
      h4: headingStyle,
      h4Padding: headingPadding,
      h5: headingStyle,
      h5Padding: headingPadding,
      h6: headingStyle,
      h6Padding: headingPadding,
      a: bodyStyle?.copyWith(
        color: theme.accentColor,
        decoration: TextDecoration.underline,
      ),
      code: bodyStyle?.copyWith(
        fontFamily: 'monospace',
        backgroundColor: theme.resources.cardBackgroundFillColorSecondary,
      ),
      blockquote: bodyStyle,
      blockquoteDecoration: g2Decoration(
        color: quoteSurface,
        borderRadius: BorderRadius.circular(4),
      ),
      codeblockDecoration: g2Decoration(
        color: quoteSurface,
        borderRadius: BorderRadius.circular(4),
      ),
      listBullet: bodyStyle,
      tableBody: bodyStyle,
      tableHead: bodyStyle?.copyWith(fontWeight: FontWeight.w600),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.resources.dividerStrokeColorDefault),
        ),
      ),
    );
  }
}

class _RemoteImagePlaceholder extends StatelessWidget {
  const _RemoteImagePlaceholder({required this.altText});

  final String altText;

  @override
  Widget build(BuildContext context) {
    final blockedLabel = AppLocalizations.of(context)
        .updateMarkdownRemoteImageBlocked(altText);
    return Semantics(
      image: true,
      label: blockedLabel,
      child: Container(
        key: const ValueKey('update-markdown-remote-image-placeholder'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        color:
            FluentTheme.of(context).resources.cardBackgroundFillColorSecondary,
        child: Text(blockedLabel),
      ),
    );
  }
}

String _normalizeMarkdown(String source, BuildContext context) {
  final boundedSource = source.length > _maximumReleaseNotesLength
      ? '${source.substring(0, _maximumReleaseNotesLength)}'
          '${AppLocalizations.of(context).updateMarkdownTruncatedSuffix}'
      : source;

  // Display raw HTML as inert text instead of allowing embedded HTML behavior.
  return boundedSource.replaceAllMapped(
    RegExp(r'<[^>]*>', multiLine: true),
    (match) => '`${match.group(0)!.replaceAll('`', r'\`')}`',
  );
}

bool _isSafeExternalUri(Uri? uri) {
  return uri != null &&
      uri.scheme.toLowerCase() == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;
}

Future<bool> _launchExternalLink(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
