// Data models shared across features.

class FTeam {
  final String id;
  final String name;
  final String shortCode;
  FTeam({required this.id, required this.name, required this.shortCode});

  factory FTeam.fromJson(Map<String, dynamic> j) => FTeam(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        shortCode: (j['short_code'] ?? '') as String,
      );
}

class FPlayer {
  final String id;
  final String name;
  final String position; // GK | OUT
  final double price;
  final String status; // available | injured | suspended | unavailable
  final String teamName;
  final String teamShort;
  final String? photoUrl;

  FPlayer({
    required this.id,
    required this.name,
    required this.position,
    required this.price,
    required this.status,
    required this.teamName,
    required this.teamShort,
    this.photoUrl,
  });

  bool get isGk => position == 'GK';
  bool get isDef => position == 'DEF';
  bool get isMid => position == 'MID';
  bool get isFwd => position == 'FWD';
  bool get isOutfield => !isGk;
  bool get isAvailable => status == 'available';

  /// Arabic label used across the pitch, picker and sheets.
  String get positionAr => switch (position) {
        'GK' => 'حارس',
        'DEF' => 'دفاع',
        'MID' => 'وسط',
        'FWD' => 'هجوم',
        _ => 'لاعب',
      };

  /// Order on the pitch: GK → DEF → MID → FWD.
  int get positionOrder => switch (position) {
        'GK' => 0,
        'DEF' => 1,
        'MID' => 2,
        'FWD' => 3,
        _ => 4,
      };

  factory FPlayer.fromJson(Map<String, dynamic> j) => FPlayer(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        position: (j['position'] ?? 'OUT') as String,
        price: (j['price'] as num).toDouble(),
        status: (j['status'] ?? 'available') as String,
        teamName: (j['real_teams']?['name'] ?? '') as String,
        teamShort: (j['real_teams']?['short_code'] ?? '') as String,
        photoUrl: (j['photo_url'] ?? j['photoUrl']) as String?,
      );
}

class FSquadPlayer {
  final String playerId;
  final double purchasedPrice;
  final FPlayer player;
  FSquadPlayer({required this.playerId, required this.purchasedPrice, required this.player});
}

class FEntry {
  final String id;
  final String name;
  final double totalPoints;
  final int bank; // free transfers bank (1-2)

  FEntry({required this.id, required this.name, required this.totalPoints, required this.bank});

  factory FEntry.fromJson(Map<String, dynamic> j) => FEntry(
        id: j['id'] as String,
        name: (j['name'] ?? 'فريقي') as String,
        totalPoints: ((j['total_points'] ?? 0) as num).toDouble(),
        bank: (j['free_transfers_bank'] ?? 1) as int,
      );
}

class FGameweek {
  final String id;
  final int number;
  final String title;
  final DateTime deadlineAt;
  final bool isPublished;
  final DateTime? publishedAt;
  FGameweek({
    required this.id,
    required this.number,
    required this.title,
    required this.deadlineAt,
    required this.isPublished,
    this.publishedAt,
  });

  factory FGameweek.fromJson(Map<String, dynamic> j) => FGameweek(
        id: j['id'] as String,
        number: j['number'] as int,
        title: (j['title'] ?? '') as String,
        deadlineAt: DateTime.parse(j['deadline_at'] as String),
        isPublished: (j['is_published'] ?? false) as bool,
        publishedAt: j['published_at'] == null
            ? null
            : DateTime.parse(j['published_at'] as String),
      );
}
