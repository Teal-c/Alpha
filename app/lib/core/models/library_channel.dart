import '../hidden_groups.dart';
import '../search.dart';
import 'channel.dart';

/// A channel of one of the sources, under the name chosen by the person.
class LibraryChannel {
  LibraryChannel(this.sourceId, this.channel, [String? name])
      : key = '$sourceId/${channel.id}',
        group = (source: sourceId, name: channel.group) {
    rename(name);
  }

  final String sourceId;
  final String key;
  final Channel channel;
  final SourceGroup group;
  late String name;
  late String searchText;

  /// Null gives back the name of the source.
  void rename(String? value) {
    name = value ?? channel.name;
    searchText = fold('$name ${channel.group}');
  }
}
