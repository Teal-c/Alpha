import 'dart:convert';

import 'package:xml/xml.dart';
import 'package:xml/xml_events.dart';

import '../models/programme.dart';

final _time = RegExp(
  r'^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})?\s*(?:([+-])(\d{2}):?(\d{2}))?',
);

/// Reads the guide as a stream: files often exceed 100 MB once unpacked.
/// Only programmes that overlap [from]..[to] are kept.
Stream<Programme> parseXmltv(
  Stream<List<int>> bytes, {
  required DateTime from,
  required DateTime to,
}) =>
    bytes
        .transform(const Utf8Decoder(allowMalformed: true))
        .toXmlEvents()
        .normalizeEvents()
        .selectSubtreeEvents((event) => event.name == 'programme')
        .toXmlNodes()
        .expand((nodes) => nodes)
        .where((node) => node is XmlElement)
        .map((node) => _programme(node as XmlElement))
        .where((p) => p != null && p.stop.isAfter(from) && p.start.isBefore(to))
        .cast<Programme>();

Programme? _programme(XmlElement element) {
  final guideId = element.getAttribute('channel')?.trim() ?? '';
  final start = parseXmltvTime(element.getAttribute('start'));
  final stop = parseXmltvTime(element.getAttribute('stop'));
  final title = element.getElement('title')?.innerText.trim() ?? '';
  if (guideId.isEmpty || start == null || stop == null || title.isEmpty) {
    return null;
  }
  final description = element.getElement('desc')?.innerText.trim() ?? '';
  return Programme(
    guideId: guideId,
    title: title,
    start: start,
    stop: stop,
    description: description.isEmpty ? null : description,
  );
}

/// Reads "20261226193000 +0100". Without an offset, the time is UTC.
DateTime? parseXmltvTime(String? value) {
  final match = _time.firstMatch(value?.trim() ?? '');
  if (match == null) return null;
  int part(int index) => int.parse(match.group(index) ?? '0');
  final local =
      DateTime.utc(part(1), part(2), part(3), part(4), part(5), part(6));
  final offset = Duration(hours: part(8), minutes: part(9));
  return match.group(7) == '-' ? local.add(offset) : local.subtract(offset);
}
