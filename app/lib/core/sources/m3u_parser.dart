import 'dart:convert';

import '../models/catchup.dart';
import '../models/channel.dart';
import 'source_exception.dart';

class M3uPlaylist {
  const M3uPlaylist({required this.channels, required this.guideUrls});

  final List<Channel> channels;
  final List<Uri> guideUrls;
}

final _attribute = RegExp(r'([A-Za-z0-9_-]+)="([^"]*)"');

M3uPlaylist parseM3u(String content) {
  final channels = <Channel>[];
  final guideUrls = <Uri>[];
  final seenIds = <String, int>{};
  _Entry? entry;
  var hasHeader = false;

  for (final raw in const LineSplitter().convert(content)) {
    final line = raw.replaceFirst('\uFEFF', '').trim();
    if (line.isEmpty) continue;

    if (line.startsWith('#EXTM3U')) {
      hasHeader = true;
      guideUrls.addAll(_guideUrls(_attributes(line)));
    } else if (line.startsWith('#EXTINF:')) {
      entry = _Entry(_attributes(line), _title(line));
    } else if (line.startsWith('#EXTGRP:')) {
      entry?.group = line.substring(8).trim();
    } else if (line.startsWith('#EXTVLCOPT:')) {
      entry?.addVlcOption(line.substring(11));
    } else if (!line.startsWith('#')) {
      final url = Uri.tryParse(line);
      if (entry != null && url != null && url.hasScheme) {
        channels.add(entry.toChannel(url, seenIds));
      }
      entry = null;
    }
  }

  if (!hasHeader && channels.isEmpty) {
    throw const SourceException(SourceFailure.invalidContent);
  }
  return M3uPlaylist(channels: channels, guideUrls: guideUrls);
}

Map<String, String> _attributes(String line) => {
      for (final match in _attribute.allMatches(line))
        match.group(1)!.toLowerCase(): match.group(2)!.trim(),
    };

Iterable<Uri> _guideUrls(Map<String, String> attributes) sync* {
  final value = attributes['url-tvg'] ?? attributes['x-tvg-url'] ?? '';
  for (final part in value.split(',')) {
    final url = Uri.tryParse(part.trim());
    if (url != null && (url.isScheme('http') || url.isScheme('https'))) {
      yield url;
    }
  }
}

/// The title follows the first comma outside quotes: attributes and titles
/// may both contain commas.
String _title(String line) {
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    if (line[i] == '"') quoted = !quoted;
    if (line[i] == ',' && !quoted) return line.substring(i + 1).trim();
  }
  return '';
}

class _Entry {
  _Entry(this.attributes, this.title) : group = attributes['group-title'] ?? '';

  final Map<String, String> attributes;
  final String title;
  final Map<String, String> headers = {};
  String group;

  void addVlcOption(String option) {
    final separator = option.indexOf('=');
    if (separator < 0) return;
    final value = option.substring(separator + 1).trim();
    switch (option.substring(0, separator).trim().toLowerCase()) {
      case 'http-user-agent':
        headers['User-Agent'] = value;
      case 'http-referrer':
        headers['Referer'] = value;
    }
  }

  Channel toChannel(Uri url, Map<String, int> seenIds) {
    final guideId = _nonEmpty(attributes['tvg-id']);
    final name =
        _nonEmpty(title) ?? _nonEmpty(attributes['tvg-name']) ?? 'Sans nom';
    // The URL is left out: it often holds a token that changes.
    final base = 'm3u:${guideId ?? ''}|$group|$name';
    final count = seenIds.update(base, (n) => n + 1, ifAbsent: () => 1);
    final logo = _nonEmpty(attributes['tvg-logo']);
    return Channel(
      id: count == 1 ? base : '$base#$count',
      name: name,
      streamUrl: url,
      group: group,
      logoUrl: logo == null ? null : Uri.tryParse(logo),
      guideId: guideId,
      number: int.tryParse(attributes['tvg-chno'] ?? ''),
      headers: Map.unmodifiable(headers),
      catchup: _catchup(),
    );
  }

  Catchup? _catchup() {
    final template = attributes['catchup-source'] ?? '';
    final days = int.tryParse(
          attributes['catchup-days'] ?? attributes['tvg-rec'] ?? '',
        ) ??
        1;
    final mode = switch (attributes['catchup'] ?? attributes['catchup-type']) {
      'append' => CatchupMode.append,
      'shift' => CatchupMode.shift,
      'flussonic' || 'fs' => CatchupMode.flussonic,
      'xc' => CatchupMode.xtream,
      'default' => CatchupMode.template,
      _ => null,
    };
    final needsTemplate =
        mode == CatchupMode.append || mode == CatchupMode.template;
    if (mode == null || days < 1 || needsTemplate && template.isEmpty) {
      return null;
    }
    return Catchup(mode: mode, days: days, template: template);
  }
}

String? _nonEmpty(String? value) =>
    value == null || value.isEmpty ? null : value;
