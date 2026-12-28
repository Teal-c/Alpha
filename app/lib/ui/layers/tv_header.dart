import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../alpha_theme.dart';
import '../widgets/channel_logo.dart';
import '../widgets/programme_when.dart';
import '../widgets/whole_lines.dart';

/// The top of the TV page: the place of the picture, and beside it the chosen
/// channel with what is on.
class TvHeader extends StatelessWidget {
  const TvHeader({
    super.key,
    required this.picture,
    required this.idle,
    required this.item,
    required this.programme,
    required this.now,
    required this.favourite,
    required this.shelf,
    required this.narrow,
  });

  final Size picture;

  /// True without a picture: the logo is in its place.
  final bool idle;
  final LibraryChannel? item;
  final Programme? programme;
  final DateTime now;
  final bool favourite;

  /// The open group, and how many channels it has.
  final String shelf;

  /// Pushed by the menu.
  final bool narrow;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox.fromSize(size: picture, child: idle ? _offer() : null),
          const SizedBox(width: 26),
          Expanded(child: _details()),
        ],
      );

  Widget? _offer() => switch (item) {
        null => null,
        final item => ColoredBox(
            color: Tone.raised,
            child: Padding(
              padding: EdgeInsets.all(picture.height * 0.22),
              child: ChannelLogo(item, letter: picture.height * 0.4),
            ),
          ),
      };

  Widget _details() {
    final item = this.item;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      item?.name ?? 'TV',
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
                ],
              ),
            ),
            if (!narrow)
              Container(
                constraints: const BoxConstraints(maxWidth: 240),
                padding: const EdgeInsets.only(left: 18),
                child: Text(
                  shelf,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, color: Tone.soft),
                ),
              ),
          ],
        ),
        if (programme case final programme? when item != null) ...[
          const SizedBox(height: 8),
          Text(
            programme.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 24,
              height: 1.2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          ProgrammeWhen(
            item: item,
            programme: programme,
            now: now,
            narrow: narrow,
          ),
          const SizedBox(height: 6),
          Expanded(child: WholeLines(programme.description ?? '')),
        ],
      ],
    );
  }
}
