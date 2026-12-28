import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:webview_windows/webview_windows.dart';

import 'trailer_html.dart';
import 'trailer_view.dart';

/// With the WebView2 of Windows, already there on Windows 11.
class WindowsTrailerView implements TrailerView {
  WindowsTrailerView(this._onEvent);

  /// Known by this browser only: it leads to the folder of the page.
  static const _host = 'bande-annonce.alpha.example';

  static Future<void>? _prepared;
  static final _folder =
      Directory(p.join(Directory.systemTemp.path, 'alpha-bande-annonce'));

  final void Function(TrailerEvent) _onEvent;
  final _heard = <StreamSubscription<Object?>>[];
  WebviewController? _view;

  /// Once for the application. Without a click, a page has no sound unless it
  /// is told so.
  static Future<void> _prepare() => _prepared ??= () async {
        await WebviewController.initializeEnvironment(
          userDataPath: p.join(_folder.path, 'navigateur'),
          additionalArguments: [
            '--autoplay-policy=no-user-gesture-required',
            // For the trials.
            if (Platform.environment.containsKey('ALPHA_MUET')) '--mute-audio',
          ].join(' '),
        );
      }();

  @override
  Future<void> open(String id) async {
    final page = File(p.join(_folder.path, 'page', 'index.html'));
    await page.parent.create(recursive: true);
    await page.writeAsString(trailerHtml(id));
    await _prepare();
    final view = _view = WebviewController();
    await view.initialize();
    await view.setBackgroundColor(const Color(0xFF000000));
    await view.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
    await view.addVirtualHostNameMapping(
      _host,
      page.parent.path,
      WebviewHostResourceAccessKind.deny,
    );
    _heard
      ..add(view.webMessage.listen((word) {
        if (trailerEventOf(word) case final event?) _onEvent(event);
      }))
      // The links of the player lead out of Alpha: back to the list.
      ..add(view.url.listen((url) {
        final uri = Uri.tryParse(url);
        if (uri != null && uri.hasAuthority && uri.host != _host) {
          _onEvent(TrailerEvent.ended);
        }
      }));
    await view.loadUrl('https://$_host/index.html?$id');
  }

  @override
  Future<void> toggle() async => _view?.executeScript('toggle()');

  @override
  Future<void> seek(int seconds) async => _view?.executeScript('seek($seconds)');

  @override
  Future<void> close() async {
    final view = _view;
    _view = null;
    for (final heard in _heard) {
      unawaited(heard.cancel());
    }
    await view?.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (_view) {
        final view? => Webview(view),
        null => const SizedBox.expand(),
      };
}
