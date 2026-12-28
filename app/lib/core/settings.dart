import 'languages.dart';

/// Every choice left to the person: a default and the values offered.
enum Setting {
  resumeLast(1, [0, 1]),
  refreshHours(24, [0, 6, 12, 24, 48]),

  /// Minutes on a channel before it is a recent one. In older files it is
  /// "historyDelay", in seconds: the old value is forgotten.
  recentAfter(30, [0, 1, 5, 10, 15, 30, 60]),

  /// Hours before a recent channel goes away, 0 for never.
  recentHours(24, [6, 12, 24, 48, 168, 0]),
  textPercent(100, [90, 100, 115, 130]),
  preview(1, [0, 1]),

  /// In older files, 1 is "yes": no longer offered, it gives the default.
  numbers(placeNumbers, [placeNumbers, sourceNumbers, noNumbers]),
  rowHeight(52, [44, 52, 64]),

  /// Up and Down on the picture: 0 the band, 1 Up is the next channel, 2 the
  /// previous one.
  arrows(1, [1, 2, 0]),
  bandSeconds(5, [3, 5, 8, 12]),
  replayMinutes(1, [1, 2, 5, 10]),
  bufferSeconds(2, [0, 1, 2, 5, 10]),
  hardware(1, [0, 1]),

  /// Places in [preferredLanguages], from 1; 0 for none.
  soundLanguage(anyLanguage, [0, 1, 2, 3, 4, 5, 6, 7]),
  subtitleLanguage(anyLanguage, [0, 1, 2, 3, 4, 5, 6, 7]),
  remindBefore(0, [0, 1, 2, 5, 10]);

  const Setting(this.initial, this.choices);

  /// The place in the open list: 1, 2, 3 in each group.
  static const placeNumbers = 2;

  /// The numbers given by the source.
  static const sourceNumbers = 3;
  static const noNumbers = 0;

  final int initial;
  final List<int> choices;
}

class Settings {
  Settings([Map<String, Object?> saved = const {}])
      : _values = {
          for (final setting in Setting.values)
            if (setting.choices.contains(saved[setting.name]))
              setting: saved[setting.name]! as int,
        };

  final Map<Setting, int> _values;

  int operator [](Setting setting) => _values[setting] ?? setting.initial;
  void operator []=(Setting setting, int value) => _values[setting] = value;

  bool on(Setting setting) => this[setting] == 1;

  Duration get replayStep => Duration(minutes: this[Setting.replayMinutes]);

  int following(Setting setting) {
    final choices = setting.choices;
    return choices[(choices.indexOf(this[setting]) + 1) % choices.length];
  }

  Map<String, int> toJson() =>
      {for (final MapEntry(:key, :value) in _values.entries) key.name: value};
}
