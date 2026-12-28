import 'package:material_ui/material_ui.dart';

import '../core/sync/account_sync.dart';
import 'messages.dart';
import 'alpha_theme.dart';

/// Signing out closes the open profile, and this dialog with it.
Future<void> showAccountDialog(BuildContext context, AccountSync account) =>
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Tone.panel,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ListenableBuilder(
              listenable: account,
              builder: (_, _) => _Signed(account: account),
            ),
          ),
        ),
      ),
    );

/// "Synchronisé à 21:40", for the settings and the dialog.
String accountState(AccountSync account) => switch (account.status) {
      SyncStatus.signedOut || SyncStatus.expired => 'Non connecté',
      SyncStatus.working when account.syncedAt == null => 'Synchronisation…',
      SyncStatus.offline => 'Hors ligne',
      _ => 'Synchronisé à ${clock(account.syncedAt!)}',
    };

class _Signed extends StatefulWidget {
  const _Signed({required this.account});

  final AccountSync account;

  @override
  State<_Signed> createState() => _SignedState();
}

class _SignedState extends State<_Signed> {
  AccountSync get account => widget.account;
  late final _email = account.email ?? '';
  bool _leaving = false;

  void _signOut() {
    if (_leaving) return;
    setState(() => _leaving = true);
    account.signOut();
  }

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Mon compte Alpha', style: TextStyle(fontSize: 22)),
          const SizedBox(height: 14),
          Text(_email, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 4),
          Text(
            account.server.authority,
            style: const TextStyle(color: Tone.soft),
          ),
          const SizedBox(height: 4),
          Text(
            account.status == SyncStatus.offline
                ? 'Hors ligne : vos changements partiront au retour de la connexion.'
                : accountState(account),
            style: const TextStyle(color: Tone.soft),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              TextButton(
                onPressed: _signOut,
                child: Text(_leaving ? 'Déconnexion…' : 'Se déconnecter'),
              ),
              const Spacer(),
              TextButton(
                onPressed: account.sync,
                child: const Text('Synchroniser'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                autofocus: true,
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Fermer'),
              ),
            ],
          ),
        ],
      );
}
