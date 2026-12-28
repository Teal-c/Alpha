import 'dart:async';
import 'dart:io';

import 'resolver.dart';

/// Every connection of this isolate finds its server with [resolver], which
/// follows [choice]. Another isolate starts without it.
///
/// The player opens by itself what does not go through the relay (".m3u8"), and
/// so does the browser of the trailers: they keep the DNS of the device.
void useDns(String? choice) {
  if (HttpOverrides.current is! _ChosenDns) HttpOverrides.global = _ChosenDns();
  resolver.follow(choice);
}

class _ChosenDns extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (url, proxyHost, proxyPort) =>
            _connect(url, proxyHost, proxyPort, context);
}

Future<ConnectionTask<Socket>> _connect(
  Uri url,
  String? proxyHost,
  int? proxyPort,
  SecurityContext? context,
) async {
  // The proxy finds the server itself.
  if (proxyHost != null) return Socket.startConnect(proxyHost, proxyPort!);
  final addresses = await resolver.find(url.host);
  if (addresses == null) {
    return url.isScheme('https')
        ? SecureSocket.startConnect(url.host, url.port, context: context)
        : Socket.startConnect(url.host, url.port);
  }
  final attempt = _Attempt(url, addresses, context);
  return ConnectionTask.fromSocket(attempt.open(), attempt.cancel);
}

/// Tries the addresses of a server one after the other.
class _Attempt {
  _Attempt(this._url, this._addresses, this._context);

  /// When there is another address to try.
  static const _patience = Duration(seconds: 3);

  final Uri _url;
  final List<InternetAddress> _addresses;
  final SecurityContext? _context;
  void Function()? _stop;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _stop?.call();
  }

  Future<Socket> open() async {
    SocketException? failure;
    for (final address in _addresses) {
      if (_cancelled) break;
      try {
        final socket = await _reach(address, isLast: address == _addresses.last);
        // The certificate is that of the name, not of the address.
        return _url.isScheme('https')
            ? await SecureSocket.secure(
                socket,
                host: _url.host,
                context: _context,
              )
            : socket;
      } on SocketException catch (error) {
        failure = error;
      }
    }
    resolver.forget(_url.host);
    throw failure ?? const SocketException('Connection attempt cancelled');
  }

  Future<Socket> _reach(InternetAddress address, {required bool isLast}) async {
    final task = await Socket.startConnect(address, _url.port);
    _stop = task.cancel;
    if (_cancelled) task.cancel();
    final socket = await (isLast
        ? task.socket
        : task.socket.timeout(_patience, onTimeout: () {
            task.cancel();
            throw const SocketException('No answer');
          }));
    _stop = socket.destroy;
    return socket;
  }
}
