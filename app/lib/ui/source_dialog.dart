import 'package:material_ui/material_ui.dart';

import '../core/library.dart';
import '../core/models/source.dart';
import 'alpha_theme.dart';
import 'source_form.dart';

/// Adds a source, or changes [source].
Future<void> showSourceDialog(
  BuildContext context,
  Library library, {
  Source? source,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => SourceDialog(library: library, source: source),
    );

class SourceDialog extends StatelessWidget {
  const SourceDialog({super.key, required this.library, this.source});

  final Library library;
  final Source? source;

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).pop();
    return Dialog(
      backgroundColor: Tone.panel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: SourceForm(
            source: source,
            onSubmit:
                source == null ? library.addSource : library.updateSource,
            onDone: close,
            onCancel: close,
          ),
        ),
      ),
    );
  }
}
