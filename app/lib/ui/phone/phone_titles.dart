import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../messages.dart';
import '../options/title_options.dart';
import '../alpha_theme.dart';
import '../widgets/poster.dart';
import 'phone_head.dart';

/// Films, series, or the list of the person, as posters.
class PhoneTitles extends StatelessWidget {
  const PhoneTitles({
    super.key,
    required this.catalogue,
    required this.onTitle,
    required this.onSearch,
  });

  final Catalogue catalogue;
  final ValueChanged<VideoTitle> onTitle;
  final VoidCallback onSearch;

  /// Three side by side on most phones.
  static const _wanted = 128.0;
  static const _gap = 12.0;

  void _options(BuildContext context, [VideoTitle? title]) =>
      unawaited(showCatalogueOptions(
        context,
        catalogue,
        title: title,
        onOpen: title == null ? null : () => onTitle(title),
      ));

  @override
  Widget build(BuildContext context) {
    final titles = catalogue.visible;
    final count = '${titles.length} titre${titles.length > 1 ? 's' : ''}';
    return Column(
      children: [
        PhoneHead(
          catalogue.mine
              ? 'Ma liste'
              : catalogue.kind == TitleKind.film
                  ? 'Films'
                  : 'Séries',
          onSearch: onSearch,
        ),
        if (!catalogue.mine)
          GroupLine(
            name: openTitleShelfName(catalogue),
            detail: count,
            entries: titleGroupEntries(catalogue),
            selected: catalogue.shelves.indexOf(catalogue.shelf),
            onSelect: (index) => catalogue.show(catalogue.shelves[index]),
            onOptions: () => _options(context),
          ),
        Expanded(
          child: titles.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    _nothing,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16, color: Tone.soft),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, size) =>
                      _posters(context, titles, size.maxWidth - _gap * 2),
                ),
        ),
      ],
    );
  }

  Widget _posters(BuildContext context, List<VideoTitle> titles, double room) {
    final across = ((room + _gap) / (_wanted + _gap)).round().clamp(2, 12);
    final width = (room - _gap * (across - 1)) / across;
    return GridView.builder(
      // Back from a title, where it was.
      key: PageStorageKey((catalogue.kind, catalogue.mine, catalogue.shelf)),
      padding: const EdgeInsets.fromLTRB(_gap, 2, _gap, _gap),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: across,
        crossAxisSpacing: _gap,
        mainAxisSpacing: 4,
        mainAxisExtent: PosterTile.heightOf(width),
      ),
      itemCount: titles.length,
      itemBuilder: (context, index) {
        final title = titles[index];
        return PosterTile(
          title,
          width: width,
          lit: false,
          progress: catalogue.watching.of(title.key)?.progress ?? 0,
          listed: catalogue.watching.list.contains(title.key),
          onTap: () => onTitle(title),
          onOptions: () => _options(context, title),
        );
      },
    );
  }

  String get _nothing => catalogue.loading
      ? 'Le catalogue se charge…'
      : catalogue.failed
          ? 'La source ne répond pas.'
          : catalogue.mine
              ? 'Vide pour l’instant. Appui long sur un film ou une série, ou '
                  '« Ajouter à ma liste » dans sa fiche.'
              : 'Rien ici pour le moment.';
}
