import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';
import '../widgets/form_keys.dart';

/// Null when the person gives up.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String initial,
  String help = '',
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _Prompt(title: title, initial: initial, help: help),
    );

class _Prompt extends StatefulWidget {
  const _Prompt({
    required this.title,
    required this.initial,
    required this.help,
  });

  final String title;
  final String initial;
  final String help;

  @override
  State<_Prompt> createState() => _PromptState();
}

class _PromptState extends State<_Prompt> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: Tone.panel,
        title: Text(widget.title),
        content: SizedBox(
          width: 420,
          child: FormKeys(
            child: TextField(
              controller: _text,
              autofocus: true,
              decoration: InputDecoration(helperText: widget.help),
              onSubmitted: Navigator.of(context).pop,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_text.text),
            child: const Text('Valider'),
          ),
        ],
      );
}
