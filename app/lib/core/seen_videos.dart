import 'catalogue.dart';

/// What the person marks as seen, or as not seen. A null episode is the film.
extension SeenVideos on Catalogue {
  bool isSeen(VideoTitle title, Episode? episode) {
    final video = feature(title, episode);
    return video != null && (watching.of(video.key)?.finished ?? false);
  }

  bool areSeen(VideoTitle title, Iterable<Episode?> episodes) =>
      episodes.isNotEmpty && episodes.every((e) => isSeen(title, e));

  void setSeen(VideoTitle title, Iterable<Episode?> episodes, bool seen) {
    final videos = [for (final e in episodes) ?feature(title, e)];
    seen ? watching.mark(videos) : watching.unmark(videos);
    arrange();
  }
}
