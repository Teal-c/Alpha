const _accents = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ç': 'c',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i', 'î': 'i',
  'ï': 'i', 'ñ': 'n', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae',
};

/// Lower case, without accents.
String fold(String text) => text
    .toLowerCase()
    .replaceAllMapped(_accented, (m) => _accents[m[0]] ?? m[0]!);

final _accented = RegExp('[à-ÿœ]');

/// Every word of the query must be present, in any order.
bool matches(String foldedText, String foldedQuery) => foldedQuery
    .split(' ')
    .where((word) => word.isNotEmpty)
    .every(foldedText.contains);
