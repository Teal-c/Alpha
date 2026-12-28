import 'dart:io';

/// The site at the address that a person [typed], or null when it is not one.
/// Only its origin counts: "alpha.exemple.org", "https://alpha.exemple.org/espace".
///
/// Everything goes through https, but for a site of the house, which rarely has
/// a certificate.
Uri? siteIn(String typed) {
  final text = typed.trim();
  if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
  final written = text.contains('://');
  final uri = Uri.tryParse(written ? text : 'https://$text');
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  final local = isLocal(uri.host);
  final scheme = written ? uri.scheme : (local ? 'http' : 'https');
  if (scheme != 'https' && !(scheme == 'http' && local)) return null;
  // Read again: the default port is not the same for both.
  return Uri(
    scheme: scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
  );
}

/// Whether [host] can only be in the house, or on this device.
bool isLocal(String host) {
  final address = InternetAddress.tryParse(host);
  if (address == null) {
    return !host.contains('.') ||
        const ['.local', '.lan', '.home.arpa', '.localhost']
            .any(host.toLowerCase().endsWith);
  }
  if (address.isLoopback || address.isLinkLocal) return true;
  final [a, b, ...] = address.rawAddress;
  return address.type == InternetAddressType.IPv6
      ? a & 0xfe == 0xfc
      : a == 10 || a == 172 && b & 0xf0 == 16 || a == 192 && b == 168;
}
