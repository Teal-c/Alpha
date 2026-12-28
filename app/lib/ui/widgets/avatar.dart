import 'package:material_ui/material_ui.dart';

import '../../core/profiles.dart';
import '../alpha_theme.dart';

/// The first letter of a profile, on its colour.
class Avatar extends StatelessWidget {
  const Avatar(this.profile, {super.key, required this.size});

  final Profile profile;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: profileTone(profile.tone),
        ),
        child: Text(
          profile.name.characters.firstOrNull?.toUpperCase() ?? '?',
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: size * 0.44,
            fontWeight: FontWeight.w700,
            color: Tone.over(profileTone(profile.tone)),
          ),
        ),
      );
}
