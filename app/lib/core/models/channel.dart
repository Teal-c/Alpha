import 'catchup.dart';

/// A live channel, whatever source it comes from.
class Channel {
  const Channel({
    required this.id,
    required this.name,
    required this.streamUrl,
    this.group = '',
    this.logoUrl,
    this.guideId,
    this.number,
    this.headers = const {},
    this.catchup,
  });

  /// Stable across refreshes, so that favourites survive a new playlist.
  final String id;
  final String name;

  /// May contain credentials: never log or display it.
  final Uri streamUrl;
  final String group;
  final Uri? logoUrl;

  /// Identifier of the channel in the XMLTV guide.
  final String? guideId;
  final int? number;
  final Map<String, String> headers;
  final Catchup? catchup;
}
