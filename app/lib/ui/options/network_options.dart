import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/network/name_server.dart';
import '../../core/network/resolver.dart';
import '../phone/phone.dart';
import 'options_panel.dart';
import 'text_prompt.dart';

const _device = 'Automatique';
const _testing = 'En cours…';

const _services = {
  'cloudflare': ('Cloudflare', 'Chiffré'),
  'google': ('Google', 'Chiffré'),
  'fdn': ('FDN', 'Chiffré'),
  'quad9': ('Quad9', 'Refusé en France'),
};

String _nameOf(String? dns) =>
    dns == null ? _device : _services[dns]?.$1 ?? _short(dns);

/// An IPv6 address may be wider than its line.
String _short(String address) =>
    address.length > 15 ? '${address.substring(0, 14)}…' : address;

/// The first place without a failure, or null when the device answers.
int? _answering() {
  for (var place = 0; place < resolver.names.length; place++) {
    if (resolver.failureOf(place) == null) return place;
  }
  return null;
}

/// For the line that opens the page.
String dnsState() => resolver.names.isNotEmpty && _answering() == null
    ? 'À vérifier'
    : _nameOf(resolver.names.firstOrNull);

String _failureName(DnsFailure failure) => switch (failure) {
      DnsFailure.silent => 'Ne répond pas',
      DnsFailure.refused => 'Refuse de répondre',
      DnsFailure.untrusted => 'Certificat refusé',
    };

String _explained() {
  final names = resolver.names;
  for (final (place, name) in names.indexed) {
    final failure = resolver.failureOf(place);
    if (failure == null) continue;
    final other = switch (_answering()) {
      final answering? => _nameOf(names[answering]),
      null => 'le DNS de l’appareil',
    };
    return '${_nameOf(name)} : ${_failureName(failure).toLowerCase()}. '
        'En attendant, Alpha utilise $other.';
  }
  return 'Le DNS trouve les serveurs d’après leur nom. Ce choix vaut pour '
      'tous vos appareils, sauf les flux « .m3u8 » et les bandes-annonces.';
}

/// Which DNS finds the servers, and which one when it fails. [probe] is the
/// name asked to try them.
Future<void> showNetwork(
  BuildContext context,
  Library library, {
  required String probe,
}) {
  /// What each place answered to the last test.
  final results = ValueNotifier<Map<int, String>>(const {});

  Future<void> check(int place) async {
    // The line stays there while it works, for the remote control.
    if (results.value[place] == _testing) return;
    final choice = resolver.choice;
    results.value = {...results.value, place: _testing};
    final (:time, :failure) = await resolver.check(probe, place);
    // Another choice was made meanwhile.
    if (choice != resolver.choice) return;
    results.value = {
      ...results.value,
      place: failure == null
          ? 'Répond en ${time.inMilliseconds} ms'
          : _failureName(failure),
    };
  }

  /// Null gives the place to the device.
  void choose(int place, String? dns) {
    final [primary, secondary] = [
      for (final i in [0, 1])
        i == place ? dns : resolver.names.elementAtOrNull(i),
    ];
    library.chooseDns(
      dnsChoice([if (primary != null) ...[primary, ?secondary]]),
    );
    results.value = const {};
    for (var i = 0; i < max(1, resolver.names.length); i++) {
      unawaited(check(i));
    }
  }

  Future<void> type(int place, String initial) async {
    var help = 'Par exemple 192.168.1.1. Demandes non chiffrées.';
    var address = initial;
    while (context.mounted) {
      final typed = await askText(
        context,
        title: 'Adresse du DNS',
        initial: address,
        help: help,
      );
      address = typed?.trim() ?? '';
      if (address.isEmpty) return;
      if (NameServer.isAddress(address)) return choose(place, address);
      help = 'Adresse non reconnue. Par exemple 192.168.1.1.';
    }
  }

  Future<void> pick(int place, String title) {
    final chosen = resolver.names.elementAtOrNull(place);
    final typed = chosen != null && !_services.containsKey(chosen);
    // The same one twice would be of no help.
    final offered = [
      for (final service in NameServer.services.keys)
        if (place == 0 || service != resolver.names.first) service,
    ];
    return showOptions(
      context,
      title: title,
      subtitle: place == 0
          ? 'Demandé en premier.'
          : 'Demandé quand le primaire ne répond pas.',
      changes: resolver,
      start: chosen == null
          ? 0
          : typed
              ? offered.length + 1
              : offered.indexOf(chosen) + 1,
      options: () => [
        Option(
          null,
          _device,
          () => choose(place, null),
          value: 'Celui de l’appareil',
          checked: chosen == null,
        ),
        for (final service in offered)
          Option(
            null,
            _services[service]!.$1,
            () => choose(place, service),
            value: _services[service]!.$2,
            checked: chosen == service,
          ),
        Option(
          null,
          'Autre adresse',
          () => unawaited(type(place, typed ? chosen : '')),
          value: typed ? _short(chosen) : null,
          checked: typed,
        ),
      ],
    );
  }

  Option place(int place, IconData icon, String title) => Option(
        icon,
        title,
        () => unawaited(pick(place, title)),
        value: _nameOf(resolver.names.elementAtOrNull(place)),
        stays: true,
      );

  List<Option> lines() => [
        place(0, Icons.looks_one_outlined, 'DNS primaire'),
        if (resolver.names.isNotEmpty)
          place(1, Icons.looks_two_outlined, 'DNS secondaire'),
        const Option.title('Contrôle'),
        for (var i = 0; i < max(1, resolver.names.length); i++)
          Option(
            Icons.network_check_rounded,
            resolver.names.isEmpty
                ? 'Tester'
                : 'Tester ${_nameOf(resolver.names[i])}',
            () => unawaited(check(i)),
            value: results.value[i],
            stays: true,
          ),
      ];

  return showSidePanel(
    context,
    (_) => ListenableBuilder(
      listenable: Listenable.merge([resolver, results]),
      builder: (_, _) => OptionsPanel(
        title: 'Réseau',
        subtitle: _explained(),
        subtitleLines: Phone.of(context) ? 5 : 4,
        options: lines,
      ),
    ),
  );
}
