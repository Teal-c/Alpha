import 'hidden_groups.dart';

enum ShelfKind { all, favourites, history, group }

enum ChannelOrder { source, name, number }

/// The set of channels being browsed.
class Shelf {
  const Shelf._(this.kind, [this.group]);
  const Shelf.group(SourceGroup group) : this._(ShelfKind.group, group);

  static const all = Shelf._(ShelfKind.all);
  static const favourites = Shelf._(ShelfKind.favourites);
  static const history = Shelf._(ShelfKind.history);

  bool get isFavourites => kind == ShelfKind.favourites;

  final ShelfKind kind;

  /// Null for the shelves that mix the sources.
  final SourceGroup? group;

  @override
  bool operator ==(Object other) =>
      other is Shelf && other.kind == kind && other.group == group;

  @override
  int get hashCode => Object.hash(kind, group);
}
