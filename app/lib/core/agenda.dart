import 'dart:async';

import 'package:flutter/foundation.dart';

import 'library.dart';
import 'models/programme.dart';
import 'models/source.dart';
import 'storage/settings_store.dart';

/// A programme to be told about when it starts.
class Plan {
  const Plan({
    required this.channelKey,
    required this.title,
    required this.start,
    required this.stop,
  });

  factory Plan.fromJson(Map<String, Object?> json) => Plan(
        channelKey: json['channel']! as String,
        title: json['title']! as String,
        start: DateTime.parse(json['start']! as String),
        stop: DateTime.parse(json['stop']! as String),
      );

  final String channelKey;
  final String title;
  final DateTime start;
  final DateTime stop;

  /// In older files, a plan could be a recording: those are left out.
  static const _kind = 'reminder';
  static List<Plan> read(List<Map<String, Object?>> saved) => [
        for (final json in saved)
          if (json['kind'] == _kind) Plan.fromJson(json),
      ];

  Map<String, Object?> toJson() => {
        'kind': _kind,
        'channel': channelKey,
        'title': title,
        'start': start.toUtc().toIso8601String(),
        'stop': stop.toUtc().toIso8601String(),
      };
}

/// The reminders. The application must be open.
class Agenda extends ChangeNotifier {
  Agenda(this._store, {required this.onDue, this.lead = _noLead});

  static Duration _noLead() => Duration.zero;

  final SettingsStore _store;
  final void Function(Plan plan) onDue;

  /// How long before the start a plan runs.
  final Duration Function() lead;
  List<Plan> plans = [];
  Timer? _timer;

  Future<void> start() async {
    plans = Plan.read(await _store.loadPlans());
    notifyListeners();
    check(DateTime.now());
    _timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => check(DateTime.now()),
    );
  }

  Plan? planFor(LibraryChannel item, Programme programme) => plans
      .where((p) =>
          p.channelKey == item.key &&
          p.start.isAtSameMomentAs(programme.start))
      .firstOrNull;

  void add(LibraryChannel item, Programme programme) {
    plans = [
      for (final p in plans)
        if (!identical(p, planFor(item, programme))) p,
      Plan(
        channelKey: item.key,
        title: programme.title,
        start: programme.start,
        stop: programme.stop,
      ),
    ]..sort((a, b) => a.start.compareTo(b.start));
    _save();
  }

  void remove(Plan plan) {
    plans = [for (final p in plans) if (!identical(p, plan)) p];
    _save();
  }

  /// The channels of [from] now belong to the source [to].
  void moveSource(String from, String to) {
    plans = [
      for (final p in plans)
        Plan(
          channelKey: movedKey(p.channelKey, from, to),
          title: p.title,
          start: p.start,
          stop: p.stop,
        ),
    ];
    _save();
  }

  /// Runs what starts now. A programme already over is dropped in silence.
  void check(DateTime now) {
    final from = now.add(lead());
    bool isDue(Plan p) => !p.start.isAfter(from);
    final due = plans.where(isDue).toList();
    if (due.isEmpty) return;
    plans = plans.where((p) => !isDue(p)).toList();
    _save();
    due.where((p) => p.stop.isAfter(now)).forEach(onDue);
  }

  void _save() {
    notifyListeners();
    unawaited(_store
        .savePlans([for (final p in plans) p.toJson()])
        .catchError((_) {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
