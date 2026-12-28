import 'package:material_ui/material_ui.dart';

import '../core/models/source.dart';
import '../core/sources/source_exception.dart';
import 'alpha_theme.dart';
import 'messages.dart';
import 'widgets/form_keys.dart';

/// Adds a source, or changes [source].
class SourceForm extends StatefulWidget {
  const SourceForm({
    super.key,
    this.source,
    required this.onSubmit,
    required this.onDone,
    required this.onCancel,
  });

  final Source? source;
  final Future<void> Function(Source source) onSubmit;
  final VoidCallback onDone;
  final VoidCallback onCancel;

  @override
  State<SourceForm> createState() => _SourceFormState();
}

class _SourceFormState extends State<SourceForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.source?.name);
  late final _location = TextEditingController(text: widget.source?.location);
  late final _username = TextEditingController(text: widget.source?.username);
  late final _password = TextEditingController(text: widget.source?.password);
  late final _guide = TextEditingController(text: widget.source?.guideUrl);
  final _send = FocusNode();
  late SourceKind _kind = widget.source?.kind ?? SourceKind.xtream;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final field in [_name, _location, _username, _password, _guide]) {
      field.dispose();
    }
    _send.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final xtream = _kind == SourceKind.xtream;
    try {
      await widget.onSubmit(Source(
        id: widget.source?.id ??
            DateTime.now().microsecondsSinceEpoch.toRadixString(36),
        name: _name.text.trim(),
        kind: _kind,
        location: _location.text.trim(),
        username: xtream ? _username.text.trim() : '',
        password: xtream ? _password.text : '',
        guideUrl: _guide.text.trim(),
      ));
      if (mounted) widget.onDone();
    } on SourceException catch (error) {
      _fail(failureMessage(error.failure));
    } on Exception {
      _fail('La source n’a pas pu être enregistrée dans le dossier de l’application.');
    }
  }

  void _finish() {
    _send.requestFocus();
    _submit();
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) => FormKeys(
        child: Form(key: _form, child: _fields()),
      );

  Widget _fields() => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.source == null ? 'Ajouter une source' : 'Modifier la source',
              style: const TextStyle(fontSize: 22),
            ),
            const SizedBox(height: 16),
            // Of another kind, it would have other channels: another source.
            if (widget.source == null) ...[
              _kinds(),
              const SizedBox(height: 16),
            ],
            _field(_name, 'Nom', first: true),
            _field(_location, switch (_kind) {
              SourceKind.xtream => 'Adresse du serveur',
              SourceKind.m3uUrl => 'Adresse de la playlist',
              SourceKind.m3uFile => 'Chemin du fichier',
            }),
            if (_kind == SourceKind.xtream) ...[
              _field(_username, 'Identifiant'),
              _field(_password, 'Mot de passe', secret: true),
            ],
            _field(_guide, 'Adresse du guide XMLTV (facultatif)', optional: true),
            if (_error case final message?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(message, style: const TextStyle(color: Tone.wrong)),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy ? null : widget.onCancel,
                  child: const Text('Annuler'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  focusNode: _send,
                  onPressed: _submit,
                  child: Text(_busy
                      ? 'Vérification…'
                      : widget.source == null
                          ? 'Ajouter'
                          : 'Enregistrer'),
                ),
              ],
            ),
          ],
        );

  Widget _kinds() => SegmentedButton<SourceKind>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: SourceKind.xtream, label: Text('Xtream')),
          ButtonSegment(value: SourceKind.m3uUrl, label: Text('Lien M3U')),
          ButtonSegment(value: SourceKind.m3uFile, label: Text('Fichier M3U')),
        ],
        selected: {_kind},
        onSelectionChanged: (value) => setState(() => _kind = value.single),
      );

  Widget _field(
    TextEditingController controller,
    String label, {
    bool secret = false,
    bool optional = false,
    bool first = false,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controller,
          autofocus: first,
          obscureText: secret,
          decoration: InputDecoration(labelText: label),
          textInputAction:
              optional || secret ? TextInputAction.done : TextInputAction.next,
          onEditingComplete: optional || secret ? _finish : null,
          validator: (value) => !optional && (value ?? '').trim().isEmpty
              ? 'À renseigner'
              : null,
        ),
      );
}
