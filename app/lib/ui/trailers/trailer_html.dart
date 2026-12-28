/// The page that holds the player of YouTube, and nothing else. It speaks to
/// the application with short words, and obeys `toggle` and `seek`.
///
/// YouTube refuses to play in a page without an address: both platforms give
/// it one.
String trailerHtml(String id) {
  assert(isVideoId(id), 'An id goes into the page as it is');
  return '''
<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<title>Bande-annonce</title>
<style>
  html, body, #player { width: 100%; height: 100%; margin: 0; border: 0; background: #000; overflow: hidden; }
</style>
</head>
<body>
<div id="player"></div>
<script>
  const say = (word) => window.Alpha
    ? window.Alpha.postMessage(word)
    : window.chrome.webview.postMessage(word)
  let player
  function onYouTubeIframeAPIReady() {
    player = new YT.Player('player', {
      videoId: '$id',
      width: '100%',
      height: '100%',
      playerVars: {
        autoplay: 1, playsinline: 1, rel: 0, fs: 0, iv_load_policy: 3,
        hl: 'fr', cc_lang_pref: 'fr', origin: location.origin,
      },
      events: {
        onReady: () => player.playVideo(),
        onStateChange: ({ data }) => {
          if (data === YT.PlayerState.PLAYING) say('playing')
          if (data === YT.PlayerState.ENDED) say('ended')
        },
        onError: () => say('refused'),
      },
    })
  }
  function toggle() {
    if (!player || !player.getPlayerState) return
    player.getPlayerState() === YT.PlayerState.PLAYING ? player.pauseVideo() : player.playVideo()
  }
  function seek(seconds) {
    if (!player || !player.getCurrentTime) return
    player.seekTo(Math.max(0, player.getCurrentTime() + seconds), true)
  }
</script>
<script src="https://www.youtube.com/iframe_api" onerror="say('unreachable')"></script>
</body>
</html>
''';
}

bool isVideoId(String id) => RegExp(r'^[\w-]{6,20}$').hasMatch(id);
