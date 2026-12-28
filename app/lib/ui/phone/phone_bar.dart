import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../options/options_panel.dart';
import '../alpha_theme.dart';
import '../stage_menus.dart';

/// The pages, under the thumb. Those that do not fit are behind the last one.
class PhoneBar extends StatelessWidget {
  const PhoneBar({
    super.key,
    required this.here,
    required this.videos,
    required this.guarded,
    required this.onPage,
    required this.onSettings,
    required this.onProfiles,
    required this.onUpdate,
  });

  final MenuPage? here;

  /// A source has films and series.
  final bool videos;
  final bool guarded;
  final ValueChanged<MenuPage> onPage;
  final VoidCallback onSettings;

  /// Null without another profile.
  final VoidCallback? onProfiles;

  /// Null when this is the last version.
  final VoidCallback? onUpdate;

  static const _height = 58.0;

  bool get _updates => onUpdate != null && !guarded;

  bool get _onMore => switch (here) {
        MenuPage.mine || MenuPage.history || MenuPage.reminders => true,
        _ => false,
      };

  void _more(BuildContext context) => unawaited(showOptions(
        context,
        title: 'Alpha',
        changes: const AlwaysStoppedAnimation(0),
        options: () => [
          if (videos) ...[
            Option(
              Icons.bookmark_outline_rounded,
              'Ma liste',
              () => onPage(MenuPage.mine),
            ),
            Option(
              Icons.history_rounded,
              'Historique',
              () => onPage(MenuPage.history),
            ),
          ],
          if (!guarded)
            Option(
              Icons.notifications_none_rounded,
              'Rappels',
              () => onPage(MenuPage.reminders),
            ),
          if (onProfiles case final change?)
            Option(Icons.switch_account_outlined, 'Changer de profil', change),
          Option(Icons.settings_outlined, 'Réglages', onSettings),
          if (_updates)
            Option(
              Icons.system_update_alt_rounded,
              'Mettre à jour Alpha',
              onUpdate,
            ),
        ],
      ));

  @override
  Widget build(BuildContext context) => Material(
        color: Tone.panel,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: _height,
            child: Row(
              children: [
                _page(MenuPage.home, Icons.home_outlined, 'Accueil'),
                _page(MenuPage.tv, Icons.live_tv_rounded, 'TV'),
                if (videos) ...[
                  _page(MenuPage.films, Icons.movie_outlined, 'Films'),
                  _page(MenuPage.series, Icons.video_library_outlined, 'Séries'),
                ],
                _item(
                  Icons.more_horiz_rounded,
                  'Plus',
                  here: _onMore,
                  marked: _updates,
                  onTap: () => _more(context),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _page(MenuPage page, IconData icon, String label) => _item(
        icon,
        label,
        here: here == page || page == MenuPage.tv && here == MenuPage.guide,
        onTap: () => onPage(page),
      );

  Widget _item(
    IconData icon,
    String label, {
    required bool here,
    required VoidCallback onTap,
    bool marked = false,
  }) {
    final color = here ? Tone.text : Tone.soft;
    return Expanded(
      child: Semantics(
        button: true,
        selected: here,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          canRequestFocus: false,
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: slideTime,
                width: 56,
                height: 28,
                decoration: BoxDecoration(
                  color: here ? Tone.line : Tone.panel,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Badge(
                  isLabelVisible: marked,
                  backgroundColor: Tone.accent,
                  child: Icon(icon, size: 22, color: color),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(fontSize: 12, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
