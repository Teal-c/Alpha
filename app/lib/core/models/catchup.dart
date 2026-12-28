enum CatchupMode { xtream, append, shift, template, flussonic }

/// How to watch past programmes of a channel, and how far back.
class Catchup {
  const Catchup({
    required this.mode,
    required this.days,
    this.template = '',
    this.serverOffset = Duration.zero,
  });

  final CatchupMode mode;
  final int days;
  final String template;

  /// Xtream servers expect their own local time, not UTC.
  final Duration serverOffset;
}
