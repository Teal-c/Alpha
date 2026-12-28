/// Why nothing plays, in words. [code] is the HTTP answer of the server, null
/// when it gave none; [answered] says whether it sent something all the same,
/// null when nobody knows.
String failureText({required int? code, required bool? answered}) =>
    switch (code) {
      null => switch (answered) {
          false => 'Le serveur ne répond pas',
          true => 'Le serveur répond, mais n’envoie pas d’image',
          null => 'Aucune image reçue du serveur',
        },
      401 || 403 => 'Le serveur refuse l’accès ($code)',
      404 || 410 => 'Introuvable sur le serveur ($code)',
      429 || 503 => 'Le serveur est occupé ($code)',
      >= 500 => 'Le serveur est en panne ($code)',
      _ => 'Le serveur refuse ($code)',
    };
