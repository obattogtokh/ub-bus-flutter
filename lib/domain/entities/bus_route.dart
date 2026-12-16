import '../../core/utils/search_utils.dart';

enum RouteDirectionFilter { all, outbound, returnDir }

class DirectionHalf {
  final String from;
  final String to;
  final int startSeq;
  final int endSeq;
  final int stopCount;

  const DirectionHalf({
    required this.from,
    required this.to,
    required this.startSeq,
    required this.endSeq,
    required this.stopCount,
  });

  String get label => '$from → $to';
}

class RouteDirections {
  final int turnaroundSeq;
  final DirectionHalf outbound;
  final DirectionHalf returnDir;

  const RouteDirections({
    required this.turnaroundSeq,
    required this.outbound,
    required this.returnDir,
  });

  bool isTerminus(int sequence) =>
      sequence == outbound.startSeq ||
      sequence == outbound.endSeq ||
      sequence == returnDir.startSeq ||
      sequence == returnDir.endSeq;
}

class BusRoute {
  final int routeId;
  final String name;
  final String nameEn;
  final int stopCount;
  final String startStation;
  final String endStation;

  /// Precomputed normalized fields for instant, zero-allocation search & ranking.
  final String codeCompact;
  final String codeEnCompact;
  final String routeNumber;
  final String routeDigits;
  final int prefixRank;
  final int numericOrder;
  final String terminusIndex;
  final String stopsIndex;
  final String fullSearchIndex;

  static final RegExp _digitsOnly = RegExp(r'^[0-9]+$');

  BusRoute({
    required this.routeId,
    required this.name,
    required this.nameEn,
    required this.stopCount,
    required this.startStation,
    required this.endStation,
    String stopsText = '',
  })  : codeCompact = SearchUtils.compactCode(name),
        codeEnCompact = SearchUtils.compactCode(nameEn),
        routeNumber = SearchUtils.extractRouteNumber(name),
        routeDigits = SearchUtils.extractLeadingDigits(
          SearchUtils.extractRouteNumber(name),
        ),
        prefixRank = SearchUtils.prefixOrder(name),
        numericOrder = int.tryParse(
              SearchUtils.extractLeadingDigits(
                SearchUtils.extractRouteNumber(name),
              ),
            ) ??
            9999,
        terminusIndex = ' ${SearchUtils.normalizeText('$startStation $endStation')} ',
        stopsIndex = ' ${SearchUtils.normalizeText(stopsText)} ',
        fullSearchIndex = ' ${SearchUtils.normalizeText(
          '$name $nameEn ${SearchUtils.compactCode(name)} '
          '${SearchUtils.compactCode(nameEn)} $startStation $endStation $stopsText',
        )} ';

  /// Computes relevance tier for a pre-normalized query; returns `null` if no match.
  /// Lower score = better match.
  int? matchScore({
    required String rawQuery,
    required String normalizedQuery,
    required String compactQuery,
    required List<String> tokens,
  }) {
    if (compactQuery.isEmpty) return 0;

    // Only match internal 8-digit routeId if user explicitly typed a long numeric ID
    if (rawQuery.length >= 6 && routeId.toString() == rawQuery) {
      return 0;
    }

    // Tier 0: Exact route code match (e.g. "ч:2", "ч2", "ch2", "шү1", "shu1")
    if (codeCompact == compactQuery ||
        (codeEnCompact.isNotEmpty && codeEnCompact == compactQuery)) {
      return 0;
    }

    // Tier 1: Exact route number match (e.g. "2" -> Ч:2, М:2; "16а" -> Ч:16А)
    if (routeNumber == compactQuery) {
      return 1;
    }

    // Tier 2: Exact numeric base match (e.g. "16" -> Ч:16А, "7" -> Ч:7а, "1" -> М:1А)
    if (routeDigits.isNotEmpty && routeDigits == compactQuery) {
      return 2;
    }

    // Tier 3: Route code or route number prefix match (e.g. "ч1" -> Ч:10..19, "6" -> Ч:60..69)
    if (codeCompact.startsWith(compactQuery) ||
        (codeEnCompact.isNotEmpty && codeEnCompact.startsWith(compactQuery)) ||
        routeNumber.startsWith(compactQuery)) {
      return 3;
    }

    // For pure-number queries ("2", "10", "120"), require whole-token match in
    // station names so "10" matches "10-р хороолол" but NOT "100 айл".
    final isNumericQuery = _digitsOnly.hasMatch(normalizedQuery);
    final stationNeedle = isNumericQuery ? ' $normalizedQuery ' : normalizedQuery;

    // Tier 4: Terminus (start/end station) direct phrase match
    if (normalizedQuery.isNotEmpty && terminusIndex.contains(stationNeedle)) {
      return 4;
    }

    // Tier 5: Any intermediate stop direct phrase match (e.g. "Сүхбаатар", "МУБИС", "120")
    if (normalizedQuery.isNotEmpty && stopsIndex.contains(stationNeedle)) {
      return 5;
    }

    // Tier 6: Multi-word AND match across code + terminus + all stops
    if (tokens.length > 1) {
      var allMatch = true;
      for (final tok in tokens) {
        if (!fullSearchIndex.contains(tok)) {
          allMatch = false;
          break;
        }
      }
      if (allMatch) return 6;
    }

    // Tier 7: Route code contains compact query (only for 2+ chars to avoid noise)
    if (compactQuery.length >= 2 &&
        (codeCompact.contains(compactQuery) ||
            (codeEnCompact.isNotEmpty && codeEnCompact.contains(compactQuery)))) {
      return 7;
    }

    return null;
  }
}
