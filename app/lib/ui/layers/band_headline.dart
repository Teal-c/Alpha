import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../../core/models/video_title.dart';
import '../../playback/playback.dart';
import '../alpha_theme.dart';
import '../messages.dart';
import '../widgets/channel_logo.dart';
import '../widgets/pane.dart';

/// The name of what plays, with everything about it in one place.
class BandHeadline extends StatelessWidget {
  const BandHeadline({
    super.key,
    required this.library,
    required this.playback,
    required this.now,
    required this.shown,
  });

  final Library library;
  final Playback playback;
  final DateTime now;

  /// The programme on air or being replayed.
  final Programme? shown;

  static const _small = TextStyle(fontSize: 17, color: Tone.soft);

  @override
  Widget build(BuildContext context) {
    final item = playback.current;
    final feature = playback.feature;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (item != null) ...[
          ChannelBadge(item, size: 76),
          const SizedBox(width: 24),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                shown?.title ?? item?.name ?? feature?.title.name ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 30,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              _line(item == null ? _aboutVideo(feature!) : _aboutChannel(item)),
              if (item != null) ?_following(item),
            ],
          ),
        ),
        const SizedBox(width: 24),
        Text(
          clock(now),
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w300),
        ),
      ],
    );
  }

  Widget _line(List<Widget> parts) => SizedBox(
        height: 26,
        child: Row(
          children: [
            for (final part in parts) ...[part, const SizedBox(width: 14)],
          ],
        ),
      );

  List<Widget> _tags() => [
        if (playback.paused) const PaneTag('Pause', color: Tone.lit),
        if (playback.speed != 1) PaneTag('× ${speedName(playback.speed)}'),
        for (final quality in playback.qualities) PaneTag(quality),
      ];

  List<Widget> _aboutChannel(LibraryChannel item) {
    final shown = this.shown;
    final replay = playback.replay;
    return [
      if (shown != null) Text(timeRange(shown), style: _small),
      if (shown != null && replay == null)
        Text(
          'encore ${shown.stop.difference(now).inMinutes + 1} min',
          style: _small,
        ),
      Flexible(
        child: Text(
          [?library.numberOf(item), item.name].join('  '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _small.copyWith(color: Tone.text, fontWeight: FontWeight.w600),
        ),
      ),
      if (replay != null)
        PaneTag(
          replay.isOnAirAt(now) ? 'En différé' : 'Replay',
          color: Tone.accent,
        ),
      ..._tags(),
    ];
  }

  List<Widget> _aboutVideo(Feature feature) {
    final episode = feature.episode;
    return [
      if (episode != null)
        Flexible(
          child: Text(
            [
              episodeName(episode),
              if (episode.name.isNotEmpty) episode.name,
            ].join(' : '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _small,
          ),
        ),
      if (playback.length > Duration.zero)
        ValueListenableBuilder(
          valueListenable: playback.position,
          builder: (_, position, _) => Text(
            'fin à ${clock(
              now.add((playback.length - position) * (1 / playback.speed)),
            )}',
            style: _small,
          ),
        ),
      ..._tags(),
    ];
  }

  Widget? _following(LibraryChannel item) {
    if (playback.replay != null) return null;
    final next = library.guide
        .upcoming(item, now)
        .where((p) => p.start.isAfter(now))
        .firstOrNull;
    if (next == null) return null;
    return Text(
      '${timeRange(next)}   ${next.title}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: _small,
    );
  }
}
