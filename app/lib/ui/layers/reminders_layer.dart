import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/agenda.dart';
import '../../core/library.dart';
import '../messages.dart';
import '../options/options_panel.dart';
import '../phone/phone.dart';
import '../alpha_theme.dart';
import '../widgets/lines_page.dart';
import '../widgets/main_menu.dart';

/// The programmes Alpha will tell about.
class RemindersLayer extends StatelessWidget {
  const RemindersLayer({
    super.key,
    required this.library,
    required this.agenda,
    required this.menu,
    required this.onClose,
  });

  final Library library;
  final Agenda agenda;
  final List<MenuEntry> menu;
  final VoidCallback onClose;

  Line _line(BuildContext context, Plan plan) {
    void options() => unawaited(showOptions(
          context,
          title: plan.title,
          changes: agenda,
          options: () => [
            Option(
              Icons.close_rounded,
              'Annuler le rappel',
              () => agenda.remove(plan),
            ),
          ],
        ));
    return (
      icon: Icons.notifications_none_rounded,
      color: Tone.accent,
      picture: null,
      title: plan.title,
      detail: [
        ?library.byKey(plan.channelKey)?.name,
        '${dayName(plan.start, DateTime.now())} ${clock(plan.start)}',
      ].join(', '),
      progress: 0,
      run: options,
      options: options,
    );
  }

  @override
  Widget build(BuildContext context) => LinesPage(
        title: 'Rappels',
        empty: Phone.of(context)
            ? 'Rien pour l’instant. Dans « TV », onglet « Programme », touchez '
                'un programme à venir.'
            : 'Rien pour l’instant. Dans le guide, OK sur un programme à venir '
                'pose un rappel.',
        sections: [
          if (agenda.plans.isNotEmpty)
            ('À venir', [for (final p in agenda.plans) _line(context, p)]),
        ],
        menu: menu,
        onClose: onClose,
      );
}
