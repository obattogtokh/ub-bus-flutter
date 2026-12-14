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
}

class BusRoute {
  final int routeId;
  final String name;
  final String nameEn;
  final int stopCount;
  final String startStation;
  final String endStation;
  final String searchIndex;

  BusRoute({
    required this.routeId,
    required this.name,
    required this.nameEn,
    required this.stopCount,
    required this.startStation,
    required this.endStation,
  }) : searchIndex = '$routeId $name $nameEn $startStation $endStation'.toLowerCase();
}
