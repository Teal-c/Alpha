import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../../core/catalogue.dart';
import '../../core/library_search.dart';
import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../../core/sources/catchup_url.dart';
import '../alpha_theme.dart';
import '../messages.dart';
import '../options/channel_options.dart';
import '../options/title_options.dart';
import '../phone/phone.dart';
import '../phone/phone_head.dart';
import '../press.dart';
import '../widgets/channel_logo.dart';
import '../widgets/pane.dart';
import '../widgets/poster.dart';
import '../widgets/slide_to.dart';

/// One field for channels and programmes, on air, to come or to watch again.
class SearchLayer extends StatefulWidget {
  const SearchLayer({
    super.key,
    required this.actions,
    required this.catalogue,
    required this.onTitle,
    required this.onClose,
    this.over = false,
  });

  /// What plays stays in sight under it.
  final bool over;

  final ChannelActions actions;
  final Catalogue catalogue;
  final ValueChanged<VideoTitle> onTitle;
  final VoidCallback onClose;

  @override
  State<SearchLayer> createState() => _SearchLayerState();
}

class _SearchLayerState extends State<SearchLayer> {
  static const _rowHeight = 70.0;

  late final _finder = LibrarySearch(widget.actions.library);
  final _keys = FocusNode(debugLabel: 'results');
  final _field = FocusNode(debugLabel: 'search');
  final _ok = Press();
  final _lists = [for (var i = 0; i < 3; i++) ScrollController()];
  List<VideoTitle> _titles = const [];
  Timer? _pause;
  int _column = 0;
  int _index = 0;

  /// The only list there is room for, on a phone, once one was chosen.
  int? _shown;

  /// The key that opened the page is still down: it must not move in the
  /// keyboard of a television.
  bool _held = false;

  bool get _phone => Phone.of(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _held = HardwareKeyboard.instance.logicalKeysPressed
          .contains(LogicalKeyboardKey.arrowDown);
      (_held ? _keys : _field).requestFocus();
      // Films and series can be found once their lists are here.
      if (widget.catalogue.available) {
        for (final kind in TitleKind.values) {
          unawaited(widget.catalogue.load(kind));
        }
      }
    });
  }

  @override
  void dispose() {
    _pause?.cancel();
    _finder.dispose();
    _keys.dispose();
    _field.dispose();
    for (final list in _lists) {
      list.dispose();
    }
    super.dispose();
  }

  int _count(int column) => switch (column) {
        0 => _finder.channels.length,
        1 => _finder.programmes.length,
        _ => _titles.length,
      };

  void _type(String text) {
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 220), () {
      _index = 0;
      _titles = widget.catalogue.find(text).take(80).toList();
      unawaited(_finder.find(text));
    });
  }

  void _toResults() {
    final column = [0, 1, 2].indexWhere((c) => _count(c) > 0);
    if (column < 0) {
      // The keyboard of a television may have been closed.
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      return;
    }
    setState(() {
      _column = column;
      _index = 0;
    });
    _keys.requestFocus();
  }

  (LibraryChannel, Programme?)? get _selected {
    if (_column == 0) {
      final item = _finder.channels.elementAtOrNull(_index);
      return item == null ? null : (item, null);
    }
    final found = _finder.programmes.elementAtOrNull(_index);
    return found == null ? null : (found.item, found.programme);
  }

  void _activate(LibraryChannel item, Programme? programme) {
    final now = DateTime.now().toUtc();
    if (programme == null || programme.isOnAirAt(now)) {
      widget.actions.play(item);
    } else if (programme.start.isAfter(now)) {
      widget.actions.showProgramme(context, item, programme);
    } else {
      widget.actions.play(item, programme);
    }
  }

  void _move(int step, bool held) {
    // The way back to the field.
    if (step < 0 && _index == 0) return _field.requestFocus();
    setState(
      () => _index = around(_index, step, _count(_column), held: held),
    );
    final list = _lists[_column];
    list.slideTo(
      (_index + 1) * _rowHeight - list.position.viewportDimension / 2,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (_held) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      _held = false;
      _field.requestFocus();
      if (event is KeyUpEvent) return KeyEventResult.handled;
    }
    if (_field.hasFocus) {
      if (event is KeyDownEvent && Press.isBack(key)) {
        widget.onClose();
        return KeyEventResult.handled;
      }
      if (event is KeyDownEvent &&
          (key == LogicalKeyboardKey.arrowDown || Press.isOk(key))) {
        _toResults();
        return KeyEventResult.handled;
      }
      // Letters are for the field, not for the shortcuts of the stage.
      return KeyEventResult.skipRemainingHandlers;
    }
    if (Press.isOk(key) && _column == 2) {
      if (event is KeyDownEvent) widget.onTitle(_titles[_index]);
      return KeyEventResult.handled;
    }
    if (Press.isOk(key)) {
      final selected = _selected;
      if (selected == null) return KeyEventResult.handled;
      final (item, programme) = selected;
      return _ok.handle(
        event,
        short: () => _activate(item, programme),
        long: () => widget.actions.showChannel(context, item, programme),
      );
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (Press.isBack(key)) {
      _field.requestFocus();
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1, event is KeyRepeatEvent);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _move(1, event is KeyRepeatEvent);
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      final way = key == LogicalKeyboardKey.arrowLeft ? -1 : 1;
      var column = _column + way;
      if (column == 1 && _count(1) == 0) column += way;
      if (column >= 0 && column < 3 && _count(column) > 0) {
        setState(() {
          _column = column;
          _index = _index.clamp(0, _count(column) - 1);
        });
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _keys,
        onKeyEvent: _onKey,
        child: Material(
          color: Tone.ground.withValues(alpha: widget.over ? 0.68 : 0.97),
          child: Padding(
            padding: _phone
                ? const EdgeInsets.fromLTRB(8, 8, 12, 0)
                : const EdgeInsets.fromLTRB(48, 40, 48, 24),
            child: ListenableBuilder(
              listenable: Listenable.merge([_finder, widget.catalogue]),
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      BackArrow(onTap: widget.onClose),
                      SizedBox(width: _phone ? 4 : 14),
                      Expanded(
                        child: TextField(
                          focusNode: _field,
                          style: TextStyle(fontSize: _phone ? 18 : 24),
                          onChanged: _type,
                          textInputAction: TextInputAction.search,
                          // Without this, the field drops the focus.
                          onEditingComplete: _toResults,
                          decoration: const InputDecoration(
                            hintText: 'Chaîne, programme, film ou série',
                            prefixIcon: Icon(Icons.search_rounded, size: 28),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: _phone ? 12 : 24),
                  Expanded(child: _results()),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _results() {
    if (_finder.text.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: _phone ? 8 : 0),
        child: Text(
          'Cherchez dans les chaînes, le direct, les programmes à venir et le replay.',
          style: TextStyle(fontSize: _phone ? 16 : 18, color: Tone.soft),
        ),
      );
    }
    if (_phone) return _oneList();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 2, child: _channelList()),
        const SizedBox(width: 28),
        Expanded(flex: 3, child: _programmeList()),
        if (widget.catalogue.available) ...[
          const SizedBox(width: 28),
          Expanded(flex: 2, child: _titleList()),
        ],
      ],
    );
  }

  Widget _oneList() {
    final columns = [0, 1, if (widget.catalogue.available) 2];
    final shown = _shown ??
        columns.firstWhere((c) => _count(c) > 0, orElse: () => columns.first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Row(
            children: [
              for (final column in columns)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: PhoneChip(
                    '${_names[column]}  ${_count(column)}',
                    chosen: column == shown,
                    onTap: () => setState(() => _shown = column),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (shown) {
            0 => _channelList(),
            1 => _programmeList(),
            _ => _titleList(),
          },
        ),
      ],
    );
  }

  static const _names = ['Chaînes', 'Programmes', 'Films et séries'];

  Widget _channelList() =>
      _list(0, _names[0], (i) => (_finder.channels[i], null));

  Widget _programmeList() =>
      _list(1, _finder.busy ? 'Programmes…' : _names[1], (i) {
        final found = _finder.programmes[i];
        return (found.item, found.programme);
      });

  Widget _titleList() => _frame(
        2,
        _names[2],
        (index, lit) => TitleRow(
          _titles[index],
          source: widget.catalogue.nameAmongSources(_titles[index].sourceId),
          lit: lit,
          over: widget.over,
          onTap: () => widget.onTitle(_titles[index]),
          onOptions: () => unawaited(showTitleOptions(
            context,
            widget.catalogue,
            _titles[index],
            onOpen: () => widget.onTitle(_titles[index]),
          )),
        ),
      );

  Widget _list(
    int column,
    String title,
    (LibraryChannel, Programme?) Function(int) at,
  ) =>
      _frame(column, title, (index, lit) {
        final (item, programme) = at(index);
        return _row(item, programme, lit);
      });

  Widget _frame(
    int column,
    String title,
    Widget Function(int index, bool lit) row,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_phone)
            Padding(
              padding: const EdgeInsets.only(left: 16, bottom: 10),
              child: Text(
                '$title  ${_count(column)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  color: widget.over ? Tone.text : Tone.accent,
                ),
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _lists[column],
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              itemExtent: _rowHeight,
              itemCount: _count(column),
              itemBuilder: (_, index) => row(
                index,
                !_phone &&
                    _keys.hasPrimaryFocus &&
                    column == _column &&
                    index == _index,
              ),
            ),
          ),
        ],
      );

  Widget _row(LibraryChannel item, Programme? programme, bool lit) {
    final now = DateTime.now().toUtc();
    final soft = lit ? Tone.onLit : Tone.soft;
    final source = widget.actions.library.nameAmongSources(item.sourceId);
    final detail = switch (programme) {
      null => item.channel.group,
      final p when p.isOnAirAt(now) => 'En direct sur ${item.name}',
      final p =>
        '${canReplay(item.channel, p, now) ? 'À revoir' : dayName(p.start, now)}, '
            '${canReplay(item.channel, p, now) ? '${dayName(p.start, now)}, ' : ''}'
            '${clock(p.start)}, ${item.name}',
    };
    return Semantics(
      button: true,
      child: InkWell(
        canRequestFocus: false,
        onTap: () => _activate(item, programme),
        onLongPress: () => widget.actions.showChannel(context, item, programme),
        onSecondaryTap: () =>
            widget.actions.showChannel(context, item, programme),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: lit
                ? Tone.lit
                : Tone.panel.withValues(alpha: widget.over ? 0.8 : 1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              ChannelBadge(item, size: 36, lit: lit),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      programme?.title ?? item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: lit ? Tone.onLit : Tone.text,
                      ),
                    ),
                    Text(
                      [if (detail.isNotEmpty) detail, ?source].join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: soft),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
