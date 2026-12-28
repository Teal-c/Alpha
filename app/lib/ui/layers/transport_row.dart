import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';

typedef TransportButton = ({IconData icon, String label, VoidCallback? run});

/// What a remote control or a mouse needs to drive the playback: play in the
/// middle, going back on its left, going on on its right. The time is at the
/// left end, the rest at the right end.
class TransportRow extends StatelessWidget {
  const TransportRow({
    super.key,
    required this.time,
    required this.buttons,
    required this.main,
    required this.split,
    required this.lit,
  });

  static const height = 88.0;

  final Widget time;
  final List<TransportButton> buttons;

  /// Play or pause, larger than the others.
  final int main;

  /// The first button of the end.
  final int split;

  /// The button under the arrows, or null.
  final int? lit;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, size) => FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: max(size.maxWidth, (buttons.length - main) * 128 + 40),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const SizedBox(width: 6),
                        // Level with the buttons, not with their names.
                        Padding(
                          padding: const EdgeInsets.only(bottom: 22),
                          child: time,
                        ),
                        const Spacer(),
                        ..._some(0, main),
                      ],
                    ),
                  ),
                  ..._some(main, main + 1),
                  Expanded(
                    child: Row(
                      children: [
                        ..._some(main + 1, split),
                        const Spacer(),
                        ..._some(split, buttons.length),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  List<Widget> _some(int from, int to) => [
        for (var i = from; i < to; i++)
          _Round(buttons[i], large: i == main, lit: i == lit),
      ];
}

class _Round extends StatelessWidget {
  const _Round(this.button, {required this.large, required this.lit});

  final TransportButton button;
  final bool large;
  final bool lit;

  @override
  Widget build(BuildContext context) {
    final size = large ? 60.0 : 50.0;
    final usable = button.run != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Semantics(
            button: true,
            label: button.label,
            excludeSemantics: true,
            enabled: usable,
            onTap: button.run,
            child: Tooltip(
              message: lit ? '' : button.label,
              child: Material(
                color: lit
                    ? Tone.lit
                    : large
                        ? Tone.text.withValues(alpha: 0.16)
                        : Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  canRequestFocus: false,
                  onTap: button.run,
                  child: SizedBox.square(
                    dimension: size,
                    child: Icon(
                      button.icon,
                      size: large ? 36 : 28,
                      color: lit
                          ? Tone.onLit
                          : Tone.text.withValues(alpha: usable ? 1 : 0.35),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // The name of the chosen button only, wider than the button.
          SizedBox(
            width: size,
            height: 22,
            child: lit
                ? OverflowBox(
                    minWidth: 0,
                    maxWidth: 220,
                    child: Text(
                      button.label,
                      maxLines: 1,
                      style: const TextStyle(fontSize: 14),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}
