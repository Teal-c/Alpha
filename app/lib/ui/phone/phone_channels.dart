import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../layers/channel_row.dart';
import '../messages.dart';
import '../options/channel_options.dart';
import '../options/group_options.dart';
import '../options/options_panel.dart';
import '../alpha_theme.dart';
import '../widgets/slide_to.dart';
import 'phone_head.dart';

/// The channels of the open group, with what each one shows.
class PhoneChannels extends StatefulWidget {
  const PhoneChannels({
    super.key,
    required this.actions,
    required this.current,
    required this.now,
    required this.onPlay,
  });

  final ChannelActions actions;
  final LibraryChannel? current;
  final DateTime now;
  final ValueChanged<LibraryChannel> onPlay;

  @override
  State<PhoneChannels> createState() => _PhoneChannelsState();
}

class _PhoneChannelsState extends State<PhoneChannels> {
  static const _height = 66.0;

  late final _rows = ScrollController(
    initialScrollOffset: (_place - 2).clamp(0, 1 << 30) * _height,
  );
  late var _shelf = library.shelf;

  Library get library => widget.actions.library;

  int get _place =>
      library.visible.indexWhere((c) => c.key == widget.current?.key);

  @override
  void didUpdateWidget(PhoneChannels old) {
    super.didUpdateWidget(old);
    final moved = library.shelf != _shelf;
    _shelf = library.shelf;
    if (!moved && old.current?.key == widget.current?.key) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(moved));
  }

  /// Another group is read from its top, or from the channel being watched. A
  /// swipe on the picture moves the list along.
  void _reveal(bool moved) {
    if (!mounted || !_rows.hasClients) return;
    final top = _place * _height;
    final view = _rows.position;
    if (moved) {
      return _rows.jumpTo((top - _height * 2).clamp(0, view.maxScrollExtent));
    }
    final seen = top >= view.pixels &&
        top + _height <= view.pixels + view.viewportDimension;
    if (_place >= 0 && !seen) _rows.slideTo(top - _height * 2);
  }

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  void _groupOptions() => unawaited(showOptions(
        context,
        title: openShelfName(library),
        subtitle: '${library.sizeOf(library.shelf)} chaînes',
        changes: library,
        options: () => groupOptions(context, library),
      ));

  @override
  Widget build(BuildContext context) {
    final items = library.visible;
    return Column(
      children: [
        GroupLine(
          name: openShelfName(library),
          detail: '${items.length} chaîne${items.length > 1 ? 's' : ''}',
          entries: groupEntries(library),
          selected: library.shelves.indexOf(library.shelf),
          onSelect: (index) => library.show(library.shelves[index]),
          onOptions: _groupOptions,
        ),
        Expanded(
          child: items.isEmpty
              ? _nothing()
              : ListView.builder(
                  controller: _rows,
                  itemExtent: _height,
                  itemCount: items.length,
                  itemBuilder: (_, index) => _row(items[index]),
                ),
        ),
      ],
    );
  }

  Widget _row(LibraryChannel item) {
    final programme = library.onAir(item, widget.now);
    return ChannelRow(
      library: library,
      item: item,
      programme: programme,
      now: widget.now,
      lit: false,
      playing: item.key == widget.current?.key,
      onTap: () => widget.onPlay(item),
      onOptions: () => unawaited(
        widget.actions.showChannel(context, item, programme),
      ),
    );
  }

  Widget _nothing() => Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          library.loading
              ? 'Les chaînes se chargent…'
              : library.shelf.isFavourites
                  ? 'Aucun favori. Appui long sur une chaîne pour en ajouter.'
                  : 'Aucune chaîne ici.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, color: Tone.soft),
        ),
      );
}

/// Over the picture of a phone on its side: another channel without leaving it.
Future<void> showPhoneChannels(
  BuildContext context, {
  required Listenable changes,
  required ChannelActions actions,
  required LibraryChannel? Function() current,
}) =>
    showSidePanel(
      context,
      (context) => ListenableBuilder(
        listenable: changes,
        builder: (_, _) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: PhoneChannels(
            actions: actions,
            current: current(),
            now: DateTime.now().toUtc(),
            onPlay: (item) {
              Navigator.of(context).pop();
              actions.play(item);
            },
          ),
        ),
      ),
    );
