import 'package:material_ui/material_ui.dart';

import '../core/update/updater.dart';
import 'alpha_theme.dart';

/// [unasked], it came by itself: a key already on its way must not start
/// anything.
Future<void> showUpdateDialog(
  BuildContext context,
  Updater updater, {
  required VoidCallback onQuit,
  bool unasked = false,
}) {
  final shown = unasked ? (Stopwatch()..start()) : null;
  if (!updater.waiting) updater.check(asked: true);
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: Tone.panel,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ListenableBuilder(
            listenable: updater,
            builder: (context, _) => _Update(
              updater: updater,
              onQuit: onQuit,
              shown: shown,
            ),
          ),
        ),
      ),
    ),
  );
}

/// "0.2.0, à jour", for the settings.
String updateState(Updater updater) => switch (updater.status) {
      UpdateStatus.checking => 'Recherche…',
      UpdateStatus.current => '${updater.version}, à jour',
      UpdateStatus.downloading => '${(updater.progress * 100).round()} %',
      UpdateStatus.available ||
      UpdateStatus.ready =>
        '${updater.release!.version} disponible',
      UpdateStatus.idle => updater.version,
    };

class _Update extends StatelessWidget {
  const _Update({
    required this.updater,
    required this.onQuit,
    this.shown,
  });

  static const _notice = Duration(milliseconds: 700);

  final Updater updater;
  final VoidCallback onQuit;
  final Stopwatch? shown;

  Future<void> _update(BuildContext context) async {
    // The button stays under the arrows while it works, without answering.
    if (updater.busy) return;
    if (shown case final shown? when shown.elapsed < _notice) return;
    if (updater.status == UpdateStatus.available) await updater.download();
    // Closed in the meantime: the person will come back to it.
    if (!context.mounted || updater.status != UpdateStatus.ready) return;
    if (await updater.install()) onQuit();
  }

  String get _state {
    if (updater.failure case final failure?) {
      return switch (failure) {
        UpdateFailure.unreachable =>
          'Le téléchargement n’a pas abouti. Vérifiez la connexion, puis réessayez.',
        UpdateFailure.damaged =>
          'Le fichier reçu n’est pas celui attendu : rien n’a été installé.',
        UpdateFailure.folder =>
          'Alpha n’a pas pu enregistrer le fichier reçu. Vérifiez la place libre, puis réessayez.',
        UpdateFailure.permission =>
          'Autorisez Alpha à installer des applications dans la page qui vient de s’ouvrir, puis revenez ici.',
        UpdateFailure.install =>
          'La mise à jour n’a pas pu s’installer. Votre version est restée en place.',
      };
    }
    return switch (updater.status) {
      UpdateStatus.checking => 'Recherche d’une nouvelle version…',
      UpdateStatus.current ||
      UpdateStatus.idle =>
        'Vous avez la dernière version.',
      UpdateStatus.downloading =>
        'Téléchargement, ${(updater.progress * 100).round()} %',
      UpdateStatus.available ||
      UpdateStatus.ready =>
        '$_steps Vos sources et vos réglages restent en place.',
    };
  }

  /// What is left to the person, on each system.
  String get _steps {
    if (!updater.installer.byItself) {
      return 'Mettez Alpha à jour depuis votre logithèque, ou avec la commande « flatpak update ».';
    }
    return updater.installer.reopens
        ? 'Alpha va se fermer, puis se rouvrir.'
        : 'Android vous demandera de confirmer, puis proposera d’ouvrir Alpha.';
  }

  @override
  Widget build(BuildContext context) {
    final release = updater.release;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          release == null
              ? 'Alpha ${updater.version}'
              : 'Alpha ${release.version} est disponible',
          style: const TextStyle(fontSize: 22),
        ),
        const SizedBox(height: 14),
        if (release != null) ...[
          for (final note in release.notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('•  $note', style: const TextStyle(fontSize: 17)),
            ),
          const SizedBox(height: 10),
        ],
        Text(
          _state,
          style: TextStyle(
            color: updater.failure == null ? Tone.soft : Tone.wrong,
          ),
        ),
        if (updater.status == UpdateStatus.downloading) ...[
          const SizedBox(height: 14),
          LinearProgressIndicator(value: updater.progress),
        ],
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              autofocus: release == null || !updater.installer.byItself,
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                release == null || !updater.installer.byItself
                    ? 'Fermer'
                    : 'Plus tard',
              ),
            ),
            const SizedBox(width: 8),
            if (release == null) ...[
              FilledButton(
                onPressed: () {
                  if (!updater.busy) updater.check(asked: true);
                },
                child: const Text('Rechercher'),
              ),
            ] else if (updater.installer.byItself)
              FilledButton(
                autofocus: true,
                onPressed: () => _update(context),
                child: const Text('Mettre à jour'),
              ),
          ],
        ),
      ],
    );
  }
}
