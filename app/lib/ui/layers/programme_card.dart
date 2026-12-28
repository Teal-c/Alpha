import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../alpha_theme.dart';
import '../widgets/programme_when.dart';

/// What the chosen programme is about, over the picture.
class ProgrammeCard extends StatelessWidget {
  const ProgrammeCard({
    super.key,
    required this.item,
    required this.programme,
    required this.now,
    this.watched = false,
  });

  final LibraryChannel item;
  final Programme programme;
  final DateTime now;
  final bool watched;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.all(22),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
        decoration: BoxDecoration(
          color: Tone.ground.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              programme.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 22,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            ProgrammeWhen(
              item: item,
              programme: programme,
              now: now,
              watched: watched,
            ),
            if (programme.description case final text? when text.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                text,
                maxLines: 8,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  color: Tone.soft,
                ),
              ),
            ],
          ],
        ),
      );
}
