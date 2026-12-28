import 'package:material_ui/material_ui.dart';

import '../phone/phone.dart';
import '../alpha_theme.dart';
import 'alpha_logo.dart';

/// Before there is anything to watch: what to do first.
class Welcome extends StatefulWidget {
  const Welcome({
    super.key,
    this.title,
    required this.text,
    required this.actions,
  });

  /// The logo when it is null.
  final String? title;
  final String text;

  /// The first one is the one expected.
  final List<(String, VoidCallback)> actions;

  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  final _first = FocusNode();

  bool get _phone => Phone.of(context);

  @override
  void initState() {
    super.initState();
    // The stage holds the focus: autofocus alone would not take it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _first.requestFocus();
    });
  }

  @override
  void dispose() {
    _first.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusScope(
        // The arrows must not reach the panels hidden behind.
        child: _page(),
      );

  Widget _page() => ColoredBox(
        color: Tone.ground,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.title case final title?) ...[
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: _phone ? 36 : 60,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
              ] else ...[
                AlphaLogo(height: _phone ? 84 : 130),
                const SizedBox(height: 28),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: Text(
                  widget.text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: _phone ? 17 : 20,
                    color: Tone.soft,
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  for (final (index, (label, run)) in widget.actions.indexed)
                    index == 0
                        ? FilledButton(
                            focusNode: _first,
                            onPressed: run,
                            child: _label(label),
                          )
                        : OutlinedButton(
                            onPressed: run,
                            child: _label(label),
                          ),
                ],
              ),
            ],
          ),
        ),
      );

  static Widget _label(String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Text(text, style: const TextStyle(fontSize: 18)),
      );
}
