import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/sync/access.dart';
import '../core/sync/account_client.dart';
import '../core/sync/site_address.dart';
import 'phone/phone.dart';
import 'alpha_theme.dart';
import 'widgets/form_keys.dart';
import 'widgets/alpha_logo.dart';

/// The only page without an account.
class SignInPage extends StatefulWidget {
  const SignInPage({super.key, required this.access, required this.onOpened});

  final Access access;
  final VoidCallback onOpened;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _form = GlobalKey<FormState>();
  late final _site = TextEditingController(text: _shown(widget.access.site));
  late final _email = TextEditingController(text: widget.access.email);
  final _password = TextEditingController();
  final _siteKeys = FocusNode();
  final _emailKeys = FocusNode();
  final _passwordKeys = FocusNode();
  final _send = FocusNode();
  bool _busy = false;
  String? _error;

  /// As people write it.
  static String _shown(Uri? site) => switch (site) {
        null => '',
        final site when site.isScheme('https') => site.authority,
        final site => '$site',
      };

  @override
  void initState() {
    super.initState();
    // The page that was here before may still hold the keys.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // On a phone, the keyboard would cover a page nobody has seen yet.
      if (!mounted || Phone.of(context)) return;
      (_site.text.isEmpty
              ? _siteKeys
              : _email.text.isEmpty
                  ? _emailKeys
                  : _passwordKeys)
          .requestFocus();
    });
  }

  @override
  void dispose() {
    _site.dispose();
    _email.dispose();
    _password.dispose();
    _siteKeys.dispose();
    _emailKeys.dispose();
    _passwordKeys.dispose();
    _send.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await widget.access
          .signIn(siteIn(_site.text)!, _email.text, _password.text);
    } on AccountException catch (refused) {
      error = switch (refused.failure) {
        AccountFailure.unreachable =>
          'Site injoignable. Vérifiez son adresse et la connexion.',
        AccountFailure.stranger =>
          'Cette adresse n’est pas celle d’un site Alpha.',
        AccountFailure.tooMany =>
          'Trop d’échecs : connexion bloquée pendant 15 minutes.',
        _ => 'Adresse ou mot de passe incorrect.',
      };
    } on FileSystemException {
      error = 'Impossible d’écrire dans le dossier d’Alpha.';
    }
    if (!mounted) return;
    if (error == null) return widget.onOpened();
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  /// The field gives the focus to the button: closed, its keyboard would leave
  /// the arrows with nothing.
  void _finish() {
    _send.requestFocus();
    _submit();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: FormKeys(child: _page(_logoHeight(context))),
              ),
            ),
          ),
        ),
      );

  /// Smaller above a keyboard: the button must stay in sight.
  static double _logoHeight(BuildContext context) =>
      Phone.of(context) || MediaQuery.viewInsetsOf(context).bottom > 0
          ? 84
          : 112;

  Widget _page(double logo) => Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(child: AlphaLogo(height: logo)),
            const SizedBox(height: 28),
            if (widget.access.email != null) ...[
              const Text(
                'Cet appareil a été déconnecté du compte. Entrez votre mot de '
                'passe pour continuer.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, color: Tone.soft),
              ),
              const SizedBox(height: 20),
            ],
            _field(
              _site,
              _siteKeys,
              'Adresse du site',
              hint: 'alpha.exemple.org',
              type: TextInputType.url,
              check: _checkSite,
            ),
            _field(
              _email,
              _emailKeys,
              'Adresse e-mail',
              type: TextInputType.emailAddress,
            ),
            _field(_password, _passwordKeys, 'Mot de passe', secret: true),
            if (_error case final message?)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(message, style: const TextStyle(color: Tone.wrong)),
              ),
            FilledButton(
              focusNode: _send,
              onPressed: _submit,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _busy ? 'Connexion…' : 'Se connecter',
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ),
          ],
        ),
      );

  static String? _checkSite(String typed) => siteIn(typed) != null
      ? null
      : typed.trim().startsWith('http://')
          ? 'Il faut une adresse en https://'
          : 'Cette adresse n’est pas valable';

  Widget _field(
    TextEditingController controller,
    FocusNode keys,
    String label, {
    String? hint,
    TextInputType? type,
    String? Function(String)? check,
    bool secret = false,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: controller,
          focusNode: keys,
          obscureText: secret,
          keyboardType: type,
          autocorrect: false,
          decoration: InputDecoration(labelText: label, hintText: hint),
          textInputAction:
              secret ? TextInputAction.done : TextInputAction.next,
          onEditingComplete: secret ? _finish : null,
          validator: (value) => (value ?? '').isEmpty
              ? 'À renseigner'
              : check?.call(value!),
        ),
      );
}
