import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../playback/playback.dart';
import 'band_tiles.dart';

/// One place of the row under the picture: what it looks like, what OK does.
typedef BandEntry = ({
  double width,
  VoidCallback run,
  Widget Function({required bool lit}) build,
});

/// The row of channels of the band: the favourites, or the recent channels
/// once asked for with the icon before them.
class BandChannels {
  BandChannels({
    required this.library,
    required this.playback,
    required this.onPlay,
    required this.onClear,
    required this.onSwitch,
  });

  static const _mostRecents = 12;

  final Library library;
  final Playback playback;
  final ValueChanged<LibraryChannel> onPlay;

  /// Empties the recent channels.
  final VoidCallback onClear;

  /// The other list was asked for.
  final VoidCallback onSwitch;

  /// Kept as they were when the band opened.
  late final List<LibraryChannel> _recents = library.recents
      .where((c) => c.key != playback.current?.key)
      .take(_mostRecents)
      .toList();

  /// The last watched first. They do not move under the arrows.
  late final List<LibraryChannel> _opened = library.favouritesByUse;

  /// The favourites first. Without any, the recent channels are more useful.
  late bool _showsRecents = library.favourites.isEmpty && _recents.isNotEmpty;

  void _switch() {
    _showsRecents = !_showsRecents;
    onSwitch();
  }

  List<BandEntry> entries(DateTime now) => [
        if (_recents.isNotEmpty)
          _link(Icons.live_tv_rounded, 'Récentes', _switch, on: _showsRecents),
        if (_showsRecents) ...[
          for (final item in _recents) _channel(item, now),
          _link(Icons.delete_outline_rounded, 'Effacer', onClear),
        ] else
          ..._favourites(now),
      ];

  Iterable<BandEntry> _favourites(DateTime now) {
    final opened = {for (final c in _opened) c.key};
    final favourites = [
      ..._opened.where(library.isFavourite),
      // Added since.
      ...library.favourites.where((c) => !opened.contains(c.key)),
    ];
    if (favourites.isNotEmpty) return favourites.map((c) => _channel(c, now));
    return [
      if (playback.current case final current?)
        (
          width: BandCard.width,
          run: () => library.toggleFavourite(current),
          build: ({required lit}) => BandCard.link(
                lit: lit,
                icon: Icons.star_outline_rounded,
                label: 'Aucun favori',
                detail: 'Ajouter ${current.name}',
                onTap: () => library.toggleFavourite(current),
              ),
        ),
    ];
  }

  BandEntry _link(
    IconData icon,
    String label,
    VoidCallback run, {
    bool? on,
  }) =>
      (
        width: BandIcon.width,
        run: run,
        build: ({required lit}) =>
            BandIcon(lit: lit, icon: icon, label: label, on: on, onTap: run),
      );

  BandEntry _channel(LibraryChannel item, DateTime now) {
    void run() => onPlay(item);
    return (
      width: BandCard.width,
      run: run,
      build: ({required lit}) => BandCard.channel(
            lit: lit,
            playing: item.key == playback.current?.key,
            item: item,
            programme: library.onAir(item, now),
            onTap: run,
          ),
    );
  }
}
