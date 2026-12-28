import 'package:material_ui/material_ui.dart';

import '../../core/models/title_facts.dart';
import '../alpha_theme.dart';
import 'kept_image.dart';

/// Who plays in a title, with their face and their part.
class PeopleList extends StatelessWidget {
  const PeopleList(this.people, {super.key});

  static const _width = 52.0;

  final List<Person> people;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (final person in people)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: _width,
                      height: _width * 1.4,
                      child: Face(person.photo, width: _width),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          person.name,
                          style: const TextStyle(fontSize: 17),
                        ),
                        if (person.role.isNotEmpty)
                          Text(
                            person.role,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              color: Tone.soft,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      );

}

/// The photo of someone, or the shape of nobody.
class Face extends StatelessWidget {
  const Face(this.photo, {super.key, required this.width});

  final Uri? photo;
  final double width;

  @override
  Widget build(BuildContext context) {
    const nobody = ColoredBox(
      color: Tone.raised,
      child: Icon(Icons.person_rounded, size: 28, color: Tone.soft),
    );
    final photo = this.photo;
    if (photo == null) return nobody;
    return Image(
      image: KeptImage.wide(
        photo,
        (width * MediaQuery.devicePixelRatioOf(context)).round(),
      ),
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => nobody,
    );
  }
}

/// Asked by TMDB wherever its data is shown.
class TmdbNotice extends StatelessWidget {
  const TmdbNotice({super.key});

  @override
  Widget build(BuildContext context) => const Text(
        'Informations et images : TMDB (themoviedb.org). Ce produit utilise '
        'l’API TMDB mais n’est ni approuvé ni certifié par TMDB.',
        style: TextStyle(fontSize: 13, height: 1.4, color: Tone.soft),
      );
}
