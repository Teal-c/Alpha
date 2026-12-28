import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../playback/playback.dart';
import '../options/channel_options.dart';
import '../alpha_theme.dart';
import '../widgets/channel_logo.dart';
import '../widgets/programme_when.dart';
import '../widgets/alpha_logo.dart';
import 'phone_head.dart';

/// Under the picture: what it shows, or what a touch would play.
class PhoneNow extends StatelessWidget {
  const PhoneNow({
    super.key,
    required this.actions,
    required this.playback,
    required this.item,
    required this.now,
    required this.onTap,
  });

  final ChannelActions actions;
  final Playback playback;

  /// The channel on the picture, or the last one when nothing plays.
  final LibraryChannel? item;
  final DateTime now;
  final VoidCallback? onTap;

  Library get library => actions.library;

  @override
  Widget build(BuildContext context) {
    final item = this.item;
    final programme = item == null
        ? null
        : playback.replay ?? library.onAir(item, now);
    final favourite = item != null && library.isFavourite(item);
    return InkWell(
      canRequestFocus: false,
      onTap: onTap,
      onLongPress: item == null
          ? null
          : () => unawaited(actions.showChannel(context, item, programme)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
        child: Row(
          children: [
            if (item != null) ...[
              ChannelBadge(item, size: 32),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: item == null
                  ? _name()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          programme?.title ?? item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (playback.current == null)
                          Text(
                            '${item.name}, dernière chaîne regardée',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _small,
                          )
                        else if (programme != null)
                          ProgrammeWhen(
                            item: item,
                            programme: programme,
                            now: now,
                            watched: playback.replay != null,
                            size: 14,
                          ),
                      ],
                    ),
            ),
            if (item != null && playback.current == null)
              PhoneIcon(
                Icons.play_circle_outline_rounded,
                'Regarder ${item.name}',
                onTap,
                size: 30,
              )
            else if (item != null)
              PhoneIcon(
                favourite ? Icons.star_rounded : Icons.star_outline_rounded,
                favourite ? 'Retirer des favoris' : 'Ajouter aux favoris',
                () => library.toggleFavourite(item),
                color: favourite ? Tone.accent : Tone.text,
              ),
            PhoneIcon(Icons.search_rounded, 'Rechercher', actions.search),
          ],
        ),
      ),
    );
  }

  static const _small = TextStyle(fontSize: 14, color: Tone.soft);

  /// A film on the picture, or nothing watched yet.
  Widget _name() => switch (playback.feature) {
        final feature? => Text(
            feature.fullName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        null => const Align(
            alignment: Alignment.centerLeft,
            child: AlphaLogo(height: 26),
          ),
      };
}
