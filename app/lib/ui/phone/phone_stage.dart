import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';

/// How a phone is filled: the picture above, the page under it, the menu at
/// the bottom. On its side, the picture alone.
class PhoneStage extends StatelessWidget {
  const PhoneStage({
    super.key,
    required this.picture,
    required this.pictured,
    required this.full,
    required this.page,
    required this.bar,
    required this.typing,
    required this.banner,
    required this.welcome,
  });

  final Widget picture;

  /// False on a page without the picture, or when nothing plays.
  final bool pictured;
  final bool full;
  final Widget page;
  final Widget bar;

  /// The page has a field: it ends where the keyboard begins.
  final bool typing;
  final Widget? banner;

  /// Alone on the screen, while there is nothing to watch.
  final Widget? welcome;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final top = media.padding.top;
    final height = min(size.width * 9 / 16, size.height * 0.45);
    final keyboard = typing ? media.viewInsets.bottom : 0.0;
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        children: [
          // Always here: rotating or changing page does not cut it.
          Positioned(
            top: full ? 0 : top,
            left: 0,
            width: size.width,
            height: full ? size.height : height,
            child: Visibility.maintain(visible: pictured, child: picture),
          ),
          if (!full)
            Positioned.fill(
              top: pictured ? top + height : 0,
              child: MediaQuery.removePadding(
                context: context,
                removeTop: pictured,
                child: Material(
                  color: Tone.ground,
                  child: Column(
                    children: [
                      Expanded(
                        child: SafeArea(
                          bottom: false,
                          child: MediaQuery.removePadding(
                            context: context,
                            removeTop: true,
                            removeBottom: true,
                            child: page,
                          ),
                        ),
                      ),
                      if (keyboard > 0) SizedBox(height: keyboard) else bar,
                    ],
                  ),
                ),
              ),
            ),
          if (welcome case final welcome?) Positioned.fill(child: welcome),
          if (banner case final banner?)
            Positioned(top: top + 10, left: 12, right: 12, child: banner),
        ],
      ),
    );
  }
}
