import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/ui/failure_text.dart';

void main() {
  test('the reason is said, with the number when there is one', () {
    String of(int? code, [bool? answered]) =>
        failureText(code: code, answered: answered);
    expect(of(null, false), 'Le serveur ne répond pas');
    expect(of(null, true), contains('n’envoie pas d’image'));
    expect(of(null), 'Aucune image reçue du serveur');
    expect(of(502, false), 'Le serveur est en panne (502)');
    expect(of(503), 'Le serveur est occupé (503)');
    expect(of(403), 'Le serveur refuse l’accès (403)');
    expect(of(404), 'Introuvable sur le serveur (404)');
    expect(of(458), 'Le serveur refuse (458)');
  });
}
