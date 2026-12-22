import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/network/access_code_session.dart';
import '../../../../data/models/login_history.dart';

/// Network class used to pick the leading icon for a login-history row.
enum LoginHistoryAddressKind {
  /// Private / LAN address (RFC1918 IPv4, loopback, link-local, IPv6 ULA,
  /// `localhost`, or a `.local` mDNS name).
  lan,

  /// FN Connect / FN ID login, including every accepted URL form of a relay
  /// portal or FN Connect host.
  fnId,

  /// Any other public-domain (or public IP) address.
  publicDomain,
}

const String kLoginHistoryLanIconAsset = 'assets/images/login_history_lan.svg';
const String kLoginHistoryDomainIconAsset =
    'assets/images/login_history_domain.svg';
const String kLoginHistoryFnIdIconAsset =
    'assets/images/login_history_fnid.svg';

/// Resolves the displayed connection address of [history] to its icon class.
///
/// Reuses the login flow's FN ID recognition ([isFnIdLoginAddress],
/// `relayPortalFnId`, `isFnConnectHost`) so every supported FN ID format —
/// bare token, `<fnId>.5ddd.com`, `5ddd.com/<fnId>`, `fnos.net/<fnId>`,
/// with or without a scheme — maps to the FN ID icon instead of being
/// mistaken for a LAN or public-domain address. Classification depends only
/// on the connection address, never on [LoginHistory.isNasLogin].
LoginHistoryAddressKind classifyLoginHistoryAddress(LoginHistory history) {
  final candidates = <String>[
    history.fnId,
    history.displayHost,
    history.host,
    history.fnConnectUrl,
  ].map((value) => value.trim()).where((value) => value.isNotEmpty).toList();

  // Explicit FN ID / FN Connect URL or host forms take precedence over the
  // host-based LAN check.
  if (candidates.any(_isFnConnectReference)) {
    return LoginHistoryAddressKind.fnId;
  }

  final displayed = history.displayHost.trim().isNotEmpty
      ? history.displayHost.trim()
      : history.host.trim();
  final host = extractLoginAddressHost(displayed) ??
      extractLoginAddressHost(history.host);
  if (host != null && isLanLoginHost(host)) {
    return LoginHistoryAddressKind.lan;
  }

  // Bare-token FN IDs have no dot; anything else is a public domain/IP.
  if (candidates.any(isFnIdLoginAddress)) {
    return LoginHistoryAddressKind.fnId;
  }
  return LoginHistoryAddressKind.publicDomain;
}

bool _isFnConnectReference(String value) {
  if (relayPortalFnId(value) != null) return true;
  final host = extractLoginAddressHost(value);
  return host != null && isFnConnectHost(host);
}

/// Extracts the lower-cased host from an address or URL entered in the login
/// form, tolerating missing schemes, paths, ports, and bracketed IPv6.
String? extractLoginAddressHost(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return null;
  final hasScheme = RegExp(
    r'^[a-zA-Z][a-zA-Z0-9+.\-]*://',
  ).hasMatch(value);
  if (!hasScheme) {
    final pathless = value.split('/').first;
    if (pathless.contains('::') && !pathless.startsWith('[')) {
      value = '[$pathless]${value.substring(pathless.length)}';
    }
    value = 'http://$value';
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) return null;
  var host = uri.host.toLowerCase();
  if (host.startsWith('[') && host.endsWith(']')) {
    host = host.substring(1, host.length - 1);
  }
  return host;
}

/// Whether [host] is a LAN / private address rather than a public endpoint.
bool isLanLoginHost(String host) {
  var value = host.trim().toLowerCase();
  if (value.startsWith('[') && value.endsWith(']')) {
    value = value.substring(1, value.length - 1);
  }
  if (value.isEmpty) return false;
  if (value == 'localhost' || value.endsWith('.localhost')) return true;
  if (value.endsWith('.local')) return true;

  final ipv4 = _parseIpv4(value);
  if (ipv4 != null) {
    final a = ipv4[0];
    final b = ipv4[1];
    return a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        a == 127 ||
        (a == 169 && b == 254);
  }
  return _isLanIpv6(value);
}

List<int>? _parseIpv4(String value) {
  final parts = value.split('.');
  if (parts.length != 4) return null;
  final octets = <int>[];
  for (final part in parts) {
    if (part.isEmpty || part.length > 3) return null;
    final octet = int.tryParse(part);
    if (octet == null || octet < 0 || octet > 255) return null;
    octets.add(octet);
  }
  return octets;
}

bool _isLanIpv6(String value) {
  if (!value.contains(':')) return false;
  if (value == '::1') return true;
  if (value.startsWith('::ffff:')) {
    final mapped = _parseIpv4(value.substring('::ffff:'.length));
    if (mapped != null) {
      final a = mapped[0];
      final b = mapped[1];
      return a == 10 ||
          (a == 172 && b >= 16 && b <= 31) ||
          (a == 192 && b == 168) ||
          a == 127 ||
          (a == 169 && b == 254);
    }
  }
  final firstHextet = value.split(':').first;
  final prefix = int.tryParse(firstHextet, radix: 16);
  if (prefix == null) return false;
  // fc00::/7 unique local addresses and fe80::/10 link-local addresses.
  return (prefix & 0xfe00) == 0xfc00 || (prefix & 0xffc0) == 0xfe80;
}

/// Leading icon for a login-history row: LAN, FN ID, or public domain.
class LoginHistoryLeadingIcon extends StatelessWidget {
  const LoginHistoryLeadingIcon({
    super.key,
    required this.history,
    required this.color,
    this.size = 18,
  });

  final LoginHistory history;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Widget icon;
    switch (classifyLoginHistoryAddress(history)) {
      case LoginHistoryAddressKind.lan:
        // The solid LAN glyph fills most of its 1024 viewBox, so it needs a
        // slightly smaller box than the stroke icons to match optically.
        final lanSize = size * 0.9;
        icon = SvgPicture.asset(
          kLoginHistoryLanIconAsset,
          width: lanSize,
          height: lanSize,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        );
      case LoginHistoryAddressKind.publicDomain:
        icon = SvgPicture.asset(
          kLoginHistoryDomainIconAsset,
          width: size,
          height: size,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        );
      case LoginHistoryAddressKind.fnId:
        // The fnOS mark fills its wider viewBox (43.89x34.33) edge to edge,
        // unlike the stroke icons whose glyphs sit inside padding.
        final fnIdWidth = size * 0.8;
        icon = SvgPicture.asset(
          kLoginHistoryFnIdIconAsset,
          width: fnIdWidth,
          height: fnIdWidth * 34.33 / 43.89,
          fit: BoxFit.contain,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        );
    }
    return Center(child: icon);
  }
}
