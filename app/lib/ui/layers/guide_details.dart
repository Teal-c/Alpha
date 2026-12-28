import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../alpha_theme.dart';
import '../widgets/programme_when.dart';

/// The selected programme, next to the picture.
class GuideDetails extends StatelessWidget {
  const GuideDetails({
    super.key,
    required this.item,
    required this.programme,
    required this.now,
    required this.loading,
    required this.favourite,
    required this.group,
    required this.narrow,
    required this.onGroups,
    this.watched = false,
  });

  final LibraryChannel? item;
  final Programme? programme;
  final DateTime now;
  final bool loading;
  final bool favourite;
  final String group;

  /// Pushed by the groups, which already show the open one.
  final bool narrow;
  final VoidCallback onGroups;

  /// True for the past programme on the picture.
  final bool watched;

  static const _small = TextStyle(fontSize: 17, color: Tone.soft);

  @override
  Widget build(BuildContext context) {
    final item = this.item;
    final programme = this.programme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                programme?.title ??
                    (loading
                        ? 'Le guide se charge…'
                        : item == null
                            ? ''
                            : 'Pas de programme annoncé'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 28,
                  height: 1.25,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (favourite)
              Icon(Icons.star_rounded, size: 24, color: Tone.accent),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: item == null
                  ? const SizedBox.shrink()
                  : ProgrammeWhen(
                      item: item,
                      programme: programme,
                      now: now,
                      narrow: narrow,
                      watched: watched,
                    )),
            if (!narrow) const SizedBox(width: 12),
            if (!narrow)
              ExcludeFocus(
                child: InkWell(
                  onTap: onGroups,
                  child: Text(
                    group,
                    maxLines: 1,
                    style: _small.copyWith(color: Tone.text),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Text(
            programme?.description ?? '',
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              height: 1.4,
              color: Tone.soft,
            ),
          ),
        ),
      ],
    );
  }
}
