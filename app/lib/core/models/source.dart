enum SourceKind { m3uUrl, m3uFile, xtream }

/// Keys start with the name of their source, or are that name alone.
String movedKey(String key, String from, String to) =>
    key == from || key.startsWith('$from/')
        ? '$to${key.substring(from.length)}'
        : key;

/// A place channels come from. Its fields are secrets: see SettingsStore.
class Source {
  const Source({
    required this.id,
    required this.name,
    required this.kind,
    required this.location,
    this.username = '',
    this.password = '',
    this.guideUrl = '',
  });

  factory Source.fromJson(Map<String, Object?> json) => Source(
        id: json['id']! as String,
        name: json['name']! as String,
        kind: SourceKind.values.byName(json['kind']! as String),
        location: json['location']! as String,
        username: json['username'] as String? ?? '',
        password: json['password'] as String? ?? '',
        guideUrl: json['guideUrl'] as String? ?? '',
      );

  final String id;
  final String name;
  final SourceKind kind;

  /// Behind a subscription, which counts the pictures sent at the same time.
  /// An open playlist does not.
  bool get isSubscription =>
      kind == SourceKind.xtream ||
      (Uri.tryParse(location)?.queryParameters.containsKey('password') ??
          false);

  /// Playlist URL, file path or server address, depending on [kind].
  final String location;
  final String username;
  final String password;

  /// Optional guide that replaces the one announced by the source.
  final String guideUrl;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'location': location,
        'username': username,
        'password': password,
        'guideUrl': guideUrl,
      };
}
