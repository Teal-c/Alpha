import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../alpha_theme.dart';
import '../widgets/channel_logo.dart';
import '../widgets/pane.dart';

/// A channel over the picture, with what is on.
class ChannelRow extends StatelessWidget {
  const ChannelRow({
    super.key,
    required this.library,
    required this.item,
    required this.programme,
    required this.now,
    required this.lit,
    required this.playing,
    required this.onTap,
    required this.onOptions,
  });

  final Library library;
  final LibraryChannel item;
  final Programme? programme;
  final DateTime now;
  final bool lit;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback onOptions;

  @override
  Widget build(BuildContext context) {
    final soft = lit ? Tone.onLit : Tone.soft;
    return Semantics(
      container: true,
      button: true,
      selected: playing,
      label: [item.name, ?programme?.title].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        canRequestFocus: false,
        onTap: onTap,
        onLongPress: onOptions,
        onSecondaryTap: onOptions,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: lit ? Tone.lit : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              if (library.showsNumbers)
                SizedBox(
                  width: 40,
                  child: Text(
                    '${library.numberOf(item) ?? ''}',
                    maxLines: 1,
                    style: TextStyle(fontSize: 16, color: soft),
                  ),
                ),
              ChannelBadge(item, size: 36, lit: lit),
              const SizedBox(width: 12),
              Expanded(child: _names(soft)),
              for (final (shown, icon) in [
                (playing, Icons.play_arrow_rounded),
                (item.channel.catchup != null, Icons.history_rounded),
                (library.isFavourite(item), Icons.star_rounded),
              ])
                if (shown)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Icon(icon, size: 19, color: soft),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _names(Color soft) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: lit
                  ? Tone.onLit
                  : playing
                      ? Tone.accent
                      : Tone.text,
            ),
          ),
          if (programme case final programme?) ...[
            Text(
              programme.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15, color: soft),
            ),
            const SizedBox(height: 4),
            ProgressLine(programme.progressAt(now), height: 3, color: soft),
          ],
        ],
      );
}
