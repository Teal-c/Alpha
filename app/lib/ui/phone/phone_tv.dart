import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../options/channel_options.dart';
import '../alpha_theme.dart';
import 'phone_channels.dart';
import 'phone_head.dart';
import 'phone_programmes.dart';

/// The channels, or the programmes of the one being watched, under the
/// picture.
class PhoneTv extends StatelessWidget {
  const PhoneTv({
    super.key,
    required this.actions,
    required this.current,
    required this.replay,
    required this.now,
    required this.programmes,
    required this.onProgrammes,
    required this.onPlay,
  });

  final ChannelActions actions;
  final LibraryChannel? current;
  final Programme? replay;
  final DateTime now;

  /// The second tab.
  final bool programmes;
  final ValueChanged<bool> onProgrammes;
  final ValueChanged<LibraryChannel> onPlay;

  @override
  Widget build(BuildContext context) {
    final item = current ?? actions.library.lastChannel;
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: Row(
            children: [
              _tab('Chaînes', programmes: false),
              _tab('Programme', programmes: true),
              PhoneIcon(Icons.search_rounded, 'Rechercher', actions.search),
              const SizedBox(width: 6),
            ],
          ),
        ),
        Expanded(
          child: !programmes
              ? PhoneChannels(
                  actions: actions,
                  current: current,
                  now: now,
                  onPlay: onPlay,
                )
              : item == null
                  ? const NoProgramme()
                  : PhoneProgrammes(
                      key: ValueKey(item.key),
                      actions: actions,
                      item: item,
                      replay: current == null ? null : replay,
                      now: now,
                      onHeader: () => onProgrammes(false),
                    ),
        ),
      ],
    );
  }

  Widget _tab(String label, {required bool programmes}) {
    final here = programmes == this.programmes;
    return Expanded(
      child: Semantics(
        button: true,
        selected: here,
        child: InkWell(
          canRequestFocus: false,
          onTap: () => onProgrammes(programmes),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: here ? FontWeight.w700 : FontWeight.w400,
                  color: here ? Tone.text : Tone.soft,
                ),
              ),
              const SizedBox(height: 6),
              AnimatedContainer(
                duration: slideTime,
                width: 32,
                height: 3,
                decoration: BoxDecoration(
                  color: here ? Tone.text : Tone.ground,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
