/// Fast Mongolian Cyrillic + Latin normalization utilities for route/stop search.
abstract final class SearchUtils {
  static const Map<int, String> _charMap = {
    // Cyrillic lowercase -> ASCII phonetic Latin
    0x0430: 'a', // а
    0x0431: 'b', // б
    0x0432: 'v', // в
    0x0433: 'g', // г
    0x0434: 'd', // д
    0x0435: 'e', // е
    0x0451: 'yo', // ё
    0x0436: 'j', // ж
    0x0437: 'z', // з
    0x0438: 'i', // и
    0x0439: 'i', // й
    0x043A: 'k', // к
    0x043B: 'l', // л
    0x043C: 'm', // м
    0x043D: 'n', // н
    0x043E: 'o', // о
    0x04E9: 'o', // ө
    0x043F: 'p', // п
    0x0440: 'r', // р
    0x0441: 's', // с
    0x0442: 't', // т
    0x0443: 'u', // у
    0x04AF: 'u', // ү
    0x0444: 'f', // ф
    0x0445: 'h', // х
    0x0446: 'ts', // ц
    0x0447: 'ch', // ч
    0x0448: 'sh', // ш
    0x0449: 'sh', // щ
    0x044A: '', // ъ
    0x044B: 'y', // ы
    0x044C: '', // ь
    0x044D: 'e', // э
    0x044E: 'yu', // ю
    0x044F: 'ya', // я
    // Common Latin diacritics in UB transit data (e.g. ShÜ:1, ZÜ:1, Övör)
    0x00FC: 'u', // ü
    0x00F6: 'o', // ö
    0x00E4: 'a', // ä
    0x00E9: 'e', // é
    0x00E8: 'e', // è
    0x00E1: 'a', // á
    0x00ED: 'i', // í
    0x00FA: 'u', // ú
    0x00F3: 'o', // ó
  };

  /// Normalizes Mongolian Cyrillic & Latin text to lowercase ASCII with spaces
  /// preserved between words, and `kh` folded to `h` so `Х:7`, `Kh:7`, `h:7`,
  /// `Сүхбаатар`, `Sukhbaatar`, `Suhbaatar` all match identically.
  static String normalizeText(String input) {
    if (input.isEmpty) return '';
    final lower = input.toLowerCase();
    final buf = StringBuffer();
    var lastSpace = true;

    for (var i = 0; i < lower.length; i++) {
      final unit = lower.codeUnitAt(i);
      final mapped = _charMap[unit];
      if (mapped != null) {
        if (mapped.isNotEmpty) {
          buf.write(mapped);
          lastSpace = false;
        }
      } else if ((unit >= 0x61 && unit <= 0x7A) ||
          (unit >= 0x30 && unit <= 0x39)) {
        // ASCII a-z, 0-9
        buf.writeCharCode(unit);
        lastSpace = false;
      } else {
        // Treat colons, hyphens, punctuation, whitespace as word separator
        if (!lastSpace) {
          buf.write(' ');
          lastSpace = true;
        }
      }
    }

    return buf.toString().trim().replaceAll('kh', 'h');
  }

  /// Compact form with ALL spaces & punctuation stripped (e.g. `Ч:16А` -> `ch16a`).
  static String compactCode(String input) {
    return normalizeText(input).replaceAll(' ', '');
  }

  /// Extracts the route suffix after `:` (or trailing alphanumeric token),
  /// e.g. `Ч:16А` -> `16a`, `ШҮ:1` -> `1`, `Д:4Z` -> `4z`.
  static String extractRouteNumber(String routeName) {
    final colonIdx = routeName.indexOf(':');
    final raw = colonIdx >= 0 ? routeName.substring(colonIdx + 1) : routeName;
    return compactCode(raw);
  }

  /// Extracts leading digits of a route number, e.g. `16a` -> `16`.
  static String extractLeadingDigits(String routeNumber) {
    final buf = StringBuffer();
    for (var i = 0; i < routeNumber.length; i++) {
      final c = routeNumber.codeUnitAt(i);
      if (c >= 0x30 && c <= 0x39) {
        buf.writeCharCode(c);
      } else {
        break;
      }
    }
    return buf.toString();
  }

  /// Natural priority for UB route prefixes so `Ч:` (main city routes) sort
  /// cleanly ahead of `М:`, `Х:`, `Д:`, `ШҮ:`, `ЗҮ:` on ties.
  static int prefixOrder(String routeName) {
    final compact = compactCode(routeName);
    if (compact.startsWith('ch')) return 0;
    if (compact.startsWith('m')) return 1;
    if (compact.startsWith('h')) return 2;
    if (compact.startsWith('d')) return 3;
    if (compact.startsWith('shu')) return 4;
    if (compact.startsWith('zu')) return 5;
    return 6;
  }
}
