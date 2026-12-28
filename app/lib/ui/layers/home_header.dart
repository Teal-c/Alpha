import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../../playback/playback.dart';
import '../alpha_theme.dart';
import '../widgets/channel_logo.dart';
import '../widgets/programme_when.dart';
import '../widgets/whole_lines.dart';

/// Beside the picture of the home page: what it shows, or what OK would play.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.item,
    required this.programme,
    required this.playback,
    required this.now,
    required this.favourite,
    required this.narrow,
  });

  /// The channel on the picture, or the last one when nothing plays.
  final LibraryChannel? item;
  final Programme? programme;
  final Playback playback;
  final DateTime now;
  final bool favourite;

  /// Pushed by the menu.
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final item = this.item;
    final name = playback.feature?.fullName ?? item?.name;
    if (name == null) return const SizedBox.shrink();
    final idle = playback.status == PlaybackStatus.idle;
    final shown = playback.feature == null ? programme : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (item != null) ...[
              ChannelBadge(item, size: 34),
              const SizedBox(width: 14),
            ],
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (favourite) ...[
              const SizedBox(width: 10),
              Icon(Icons.star_rounded, size: 22, color: Tone.accent),
            ],
            if (idle) ...[
              const SizedBox(width: 14),
              const Flexible(
                child: Text(
                  'Dernière chaîne regardée',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: Tone.soft),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        if (shown != null) ...[
          Text(
            shown.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 24,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
        ],
        if (item != null && shown != null)
          ProgrammeWhen(
            item: item,
            programme: shown,
            now: now,
            narrow: narrow,
            watched: playback.replay != null,
          ),
        const SizedBox(height: 6),
        Expanded(child: WholeLines(shown?.description ?? '')),
      ],
    );
  }
}
