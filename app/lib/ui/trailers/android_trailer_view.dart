import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'trailer_html.dart';
import 'trailer_view.dart';

class AndroidTrailerView implements TrailerView {
  AndroidTrailerView(this._onEvent);

  /// The page is not there: it is only who asks, for YouTube.
  static const _address = 'https://bande-annonce.alpha.example/';

  final void Function(TrailerEvent) _onEvent;
  WebViewController? _view;

  @override
  Future<void> open(String id) async {
    final view = _view = WebViewController();
    await view.setJavaScriptMode(JavaScriptMode.unrestricted);
    await view.setBackgroundColor(const Color(0xFF000000));
    await view.addJavaScriptChannel(
      'Alpha',
      onMessageReceived: (message) {
        if (trailerEventOf(message.message) case final event?) _onEvent(event);
      },
    );
    // The links of the player lead out of Alpha: none is followed.
    await view.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (request) => request.isMainFrame
            ? NavigationDecision.prevent
            : NavigationDecision.navigate,
      ),
    );
    // A remote does not touch the page.
    if (view.platform case final AndroidWebViewController android) {
      await android.setMediaPlaybackRequiresUserGesture(false);
    }
    await view.loadHtmlString(trailerHtml(id), baseUrl: _address);
  }

  @override
  Future<void> toggle() async => _view?.runJavaScript('toggle()');

  @override
  Future<void> seek(int seconds) async => _view?.runJavaScript('seek($seconds)');

  /// An empty page: nothing goes on sounding behind.
  @override
  Future<void> close() async {
    final view = _view;
    _view = null;
    await view?.loadHtmlString('');
  }

  @override
  Widget build(BuildContext context) => switch (_view) {
        final view? => WebViewWidget(controller: view),
        null => const SizedBox.expand(),
      };
}
