/// A group of one source: another one may use the same name.
typedef SourceGroup = ({String source, String name});

/// The groups the person hid, as they are written in the preferences and in
/// the account: "#s1/live:Sport", "#s1/film:Action".
///
/// In older files they hold for every source: "Sport", "#film:Action". Those are
/// still understood, and split between the sources once one of them differs.
extension type const HiddenGroups(Set<String> keys) {
  static const live = 'live';

  static String _key(String kind, SourceGroup group) =>
      '#${group.source}/$kind:${group.name}';

  static String _old(String kind, String name) =>
      kind == live ? name : '#$kind:$name';

  static final _oldTitle = RegExp('^#(film|series):(.*)', dotAll: true);
  static final _own = RegExp('^#[^/:]+/[^/:]+:');

  bool has(String kind, SourceGroup group) =>
      keys.contains(_key(kind, group)) ||
      keys.contains(_old(kind, group.name));

  /// [sources] are those where a group of that name may exist: they keep
  /// hidden what was hidden for all.
  void set(
    String kind,
    SourceGroup group,
    bool hidden, {
    required Iterable<String> sources,
  }) {
    if (has(kind, group) == hidden) return;
    if (hidden) {
      keys.add(_key(kind, group));
      return;
    }
    if (keys.remove(_old(kind, group.name))) {
      for (final source in sources) {
        keys.add(_key(kind, (source: source, name: group.name)));
      }
    }
    keys.remove(_key(kind, group));
  }

  static bool _isOf(String key, String kind, String source) =>
      _own.hasMatch(key)
          ? key.startsWith('#$source/$kind:')
          : (_oldTitle.firstMatch(key)?[1] ?? live) == kind;

  /// How many are written for a kind in a source, whether or not it is read.
  int count(String kind, String source) =>
      keys.where((key) => _isOf(key, kind, source)).length;

  bool any(String kind, String source) =>
      keys.any((key) => _isOf(key, kind, source));

  /// Before a source is added: what was hidden was hidden in the others.
  void split(Iterable<String> sources) {
    if (sources.isEmpty) return;
    for (final key in [...keys]) {
      if (_own.hasMatch(key)) continue;
      final title = _oldTitle.firstMatch(key);
      keys.remove(key);
      for (final source in sources) {
        keys.add(_key(
          title?[1] ?? live,
          (source: source, name: title?[2] ?? key),
        ));
      }
    }
  }

  /// The same, once the source [from] is called [to].
  Set<String> moved(String from, String to) => {
        for (final key in keys)
          key.startsWith('#$from/') ? '#$to/${key.substring(from.length + 2)}' : key,
      };

  /// The source of a key, or null when it holds for all.
  static String? sourceOf(String key) => _own.hasMatch(key)
      ? key.substring(1, key.indexOf('/'))
      : null;
}
