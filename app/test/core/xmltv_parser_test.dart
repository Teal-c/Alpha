import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/sources/xmltv_parser.dart';

void main() {
  test('converts offsets to UTC', () {
    expect(parseXmltvTime('20261226193000 +0100'),
        DateTime.utc(2026, 12, 26, 18, 30));
    expect(parseXmltvTime('20261226193000 -0530'),
        DateTime.utc(2026, 12, 27, 1));
    expect(parseXmltvTime('bad'), isNull);
  });

  test('keeps valid programmes of the requested window', () async {
    const guide = '''
<tv>
<programme start="20261226180000 +0000" stop="20261226190000 +0000" channel="a"><title>Journal</title><desc>Les titres &amp; la météo</desc></programme>
<programme start="20261220180000 +0000" stop="20261220190000 +0000" channel="a"><title>Ancien</title></programme>
<programme start="x" stop="y" channel="a"><title>Invalide</title></programme>
</tv>''';
    final bytes = utf8.encode(guide);
    final programmes = await parseXmltv(
      // Small chunks cut the accents in two, as the network does.
      Stream.fromIterable([
        for (var i = 0; i < bytes.length; i += 7)
          bytes.sublist(i, (i + 7).clamp(0, bytes.length)),
      ]),
      from: DateTime.utc(2026, 12, 26),
      to: DateTime.utc(2026, 12, 28),
    ).toList();
    expect(programmes.single.title, 'Journal');
    expect(programmes.single.description, 'Les titres & la météo');
    expect(
      programmes.single.progressAt(DateTime.utc(2026, 12, 26, 18, 30)),
      0.5,
    );
  });
}
