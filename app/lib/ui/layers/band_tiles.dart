import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../alpha_theme.dart';
import '../widgets/channel_logo.dart';

typedef QuickAction = ({
  IconData icon,
  String label,
  String value,
  VoidCallback run,
});

/// The way to another screen or list, small, before the channels.
class BandIcon extends StatelessWidget {
  const BandIcon({
    super.key,
    required this.lit,
    required this.icon,
    required this.label,
    required this.onTap,
    this.on,
  });

  static const width = 100.0;

  final bool lit;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Whether its list is the one shown, or null when it opens a screen.
  final bool? on;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        toggled: on,
        child: _BandTile(
          lit: lit,
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 30,
                color: lit
                    ? Tone.onLit
                    : on ?? false
                        ? Tone.accent
                        : Tone.text,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: lit
                      ? Tone.onLit
                      : on ?? false
                          ? Tone.accent
                          : Tone.soft,
                ),
              ),
              // Still told when the arrows are on it.
              if (on case final on?)
                Container(
                  width: 24,
                  height: 3,
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    color: on ? Tone.accent : null,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ],
          ),
        ),
      );
}

/// A channel with what it shows now.
class BandCard extends StatelessWidget {
  const BandCard.link({
    super.key,
    required this.lit,
    required IconData this.icon,
    required this.label,
    required this.detail,
    required this.onTap,
  })  : item = null,
        playing = false;

  BandCard.channel({
    super.key,
    required this.lit,
    required this.playing,
    required LibraryChannel this.item,
    required Programme? programme,
    required this.onTap,
  })  : icon = null,
        label = item.name,
        detail = programme?.title;

  static const width = 142.0;
  static const height = 92.0;

  final bool lit;

  /// The channel on the picture.
  final bool playing;
  final IconData? icon;
  final String label;
  final String? detail;
  final LibraryChannel? item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final strong = lit
        ? Tone.onLit
        : playing
            ? Tone.accent
            : Tone.text;
    final soft = lit ? Tone.onLit : Tone.soft;
    return Semantics(
      button: true,
      child: _BandTile(
        lit: lit,
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (item case final item?)
              ChannelBadge(item, size: 28, lit: lit)
            else
              Icon(icon, size: 28, color: soft),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: strong,
              ),
            ),
            if (detail case final detail?) ...[
              const SizedBox(height: 2),
              Text(
                detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, height: 1.2, color: soft),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BandTile extends StatelessWidget {
  const _BandTile({
    required this.lit,
    required this.padding,
    required this.onTap,
    required this.child,
  });

  final bool lit;
  final EdgeInsets padding;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => InkWell(
        canRequestFocus: false,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: BandCard.height,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: padding,
          decoration: BoxDecoration(
            color: lit ? Tone.lit : Tone.raised,
            borderRadius: BorderRadius.circular(12),
          ),
          child: child,
        ),
      );
}

class QuickTile extends StatelessWidget {
  const QuickTile(this.action, {super.key, required this.lit});

  static const width = 128.0;
  static const height = 88.0;

  final QuickAction action;
  final bool lit;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '${action.label} ${action.value}',
        excludeSemantics: true,
        onTap: action.run,
        child: InkWell(
          canRequestFocus: false,
          onTap: action.run,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: lit ? Tone.lit : null,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  action.icon,
                  size: 27,
                  color: lit ? Tone.onLit : Tone.text,
                ),
                const SizedBox(height: 4),
                for (final (text, color) in [
                  (action.label, lit ? Tone.onLit : Tone.text),
                  (action.value, lit ? Tone.onLit : Tone.accent),
                ])
                  if (text.isNotEmpty)
                    Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: color),
                    ),
              ],
            ),
          ),
        ),
      );
}
