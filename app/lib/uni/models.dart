// Models for the University Fantasy League app (public.uni_* tables).

import 'package:flutter/material.dart';

double _d(dynamic v, [double fallback = 0]) =>
    v == null ? fallback : (v as num).toDouble();

int _i(dynamic v, [int fallback = 0]) =>
    v == null ? fallback : (v as num).toInt();

Color? _hexColor(String? hex) {
  if (hex == null || hex.isEmpty) return null;
  var h = hex.replaceAll('#', '').trim();
  if (h.length == 6) h = 'FF$h';
  final value = int.tryParse(h, radix: 16);
  return value == null ? null : Color(value);
}

/// Batches a manager can belong to at registration. Mirrors the university
/// cohorts (uni_clubs short codes). Stored on app.profiles.batch and used for
/// the automatic batch league.
const List<String> kUniBatches = ['12', '30', '31', '33', '34', '35'];

class UniClub {
  final String id;
  final String name;
  final String shortName;
  final Color color;
  final String? logoUrl;

  UniClub({
    required this.id,
    required this.name,
    required this.shortName,
    this.color = const Color(0xFF1D4630),
    this.logoUrl,
  });

  factory UniClub.fromJson(Map<String, dynamic> j) => UniClub(
    id: j['id'] as String,
    name: (j['name'] ?? '') as String,
    shortName: (j['short_name'] ?? '') as String,
    color: _hexColor(j['color'] as String?) ?? const Color(0xFF1D4630),
    logoUrl: j['logo_url'] as String?,
  );
}

class UniPlayer {
  final String id;
  final String clubId;
  final String name;
  final String position; // GK | DEF | MID | FWD
  final double price;
  final double priceChange;
  final String? photoUrl;
  final bool isActive;

  /// availability / injury news:
  /// 'available' | 'doubtful' | 'injured' | 'suspended' | 'unavailable'.
  final String status;
  final String? news;

  /// Short reason shown next to the badge (e.g. "Hamstring").
  final String? statusNote;

  /// Expected return gameweek number (null = no date known).
  final int? returnGameweek;
  final UniClub? club;

  UniPlayer({
    required this.id,
    required this.clubId,
    required this.name,
    required this.position,
    required this.price,
    this.priceChange = 0,
    this.photoUrl,
    this.isActive = true,
    this.status = 'available',
    this.news,
    this.statusNote,
    this.returnGameweek,
    this.club,
  });

  bool get isGk => position == 'GK';

  bool get isDoubtful => status == 'doubtful';
  bool get isUnavailable => status == 'unavailable';
  bool get isInjured => status == 'injured';
  bool get isSuspended => status == 'suspended';

  /// True whenever the player carries a problem flag (not fully available).
  bool get hasFlag => status != 'available';

  /// Shirt badge code: S / I / D / OUT (OK when available). Mirrors
  /// `public.uni_player_status_code` on the server.
  String get statusCode => switch (status) {
    'suspended' => 'S',
    'injured' => 'I',
    'doubtful' => 'D',
    'unavailable' => 'OUT',
    _ => 'OK',
  };

  /// The reason line to show under a badge: the admin note, falling back to
  /// the free-text news, plus the return gameweek when known.
  String? get availabilityReason {
    final reason = (statusNote?.trim().isNotEmpty ?? false)
        ? statusNote!.trim()
        : (news?.trim().isNotEmpty ?? false)
        ? news!.trim()
        : null;
    if (returnGameweek != null) {
      return reason == null
          ? 'GW$returnGameweek'
          : '$reason · GW$returnGameweek';
    }
    return reason;
  }

  String get positionShort => position;

  /// The player's batch, derived from the club name ("Batch 30" → "30").
  String get batch {
    final match = RegExp(
      r'\d+',
    ).firstMatch(club?.shortName ?? club?.name ?? '');
    return match?.group(0) ?? '—';
  }

  factory UniPlayer.fromJson(Map<String, dynamic> j) {
    final clubJson = j['uni_clubs'];
    return UniPlayer(
      id: j['id'] as String,
      clubId: j['club_id'] as String,
      name: (j['name'] ?? '') as String,
      position: (j['position'] ?? 'MID') as String,
      price: _d(j['price'], 4),
      priceChange: _d(j['price_change']),
      photoUrl: j['photo_url'] as String?,
      isActive: (j['is_active'] ?? true) as bool,
      status: (j['status'] ?? 'available') as String,
      news: j['news'] as String?,
      statusNote: j['status_note'] as String?,
      returnGameweek: (j['return_gameweek'] as num?)?.toInt(),
      club: clubJson is Map<String, dynamic>
          ? UniClub.fromJson(clubJson)
          : null,
    );
  }
}

class UniSquadPlayer {
  final String id;
  final UniPlayer player;
  final bool isStarter;
  final bool isCaptain;
  final bool isVice;
  final int? subOrder;
  final int? slot;
  final DateTime? createdAt;
  final double purchasePrice;

  /// Points-screen auto-sub markers (server-applied, from `uni_squad_gameweek`).
  /// [subIn] = came off the bench; [subOut] = replaced by a bench player.
  final bool subIn;
  final bool subOut;

  UniSquadPlayer({
    required this.id,
    required this.player,
    required this.isStarter,
    required this.isCaptain,
    required this.isVice,
    this.subOrder,
    this.slot,
    this.createdAt,
    required this.purchasePrice,
    this.subIn = false,
    this.subOut = false,
  });

  factory UniSquadPlayer.fromJson(Map<String, dynamic> j) => UniSquadPlayer(
    id: j['id'] as String,
    player: UniPlayer.fromJson(
      (j['uni_players'] as Map).cast<String, dynamic>(),
    ),
    isStarter: (j['is_starter'] ?? false) as bool,
    isCaptain: (j['is_captain'] ?? false) as bool,
    isVice: (j['is_vice'] ?? false) as bool,
    subOrder: j['sub_order'] == null ? null : _i(j['sub_order']),
    slot: j['slot'] == null ? null : _i(j['slot']),
    createdAt: j['created_at'] == null
        ? null
        : DateTime.tryParse(j['created_at'] as String),
    purchasePrice: _d(j['purchase_price']),
    subIn: (j['sub_in'] ?? false) as bool,
    subOut: (j['sub_out'] ?? false) as bool,
  );
}

class UniSquad {
  final String id;
  final String userId;
  final String name;
  final double bank;
  final int freeTransfers;
  final List<UniSquadPlayer> players;

  UniSquad({
    required this.id,
    required this.userId,
    required this.name,
    required this.bank,
    required this.freeTransfers,
    this.players = const [],
  });

  /// Starters in stable pitch order: GK → DEF → MID → FWD, then by slot.
  /// Slot is persisted by the backend, so a refresh never reshuffles the XI.
  List<UniSquadPlayer> get starters {
    final list = players.where((p) => p.isStarter).toList();
    list.sort((a, b) {
      final byPos = _posOrder(
        a.player.position,
      ).compareTo(_posOrder(b.player.position));
      if (byPos != 0) return byPos;
      final bySlot = (a.slot ?? 999).compareTo(b.slot ?? 999);
      if (bySlot != 0) return bySlot;
      final byCreated = _createdKey(a).compareTo(_createdKey(b));
      if (byCreated != 0) return byCreated;
      return a.player.name.compareTo(b.player.name);
    });
    return list;
  }

  /// Bench in fixed display order: GK → DEF → MID → FWD, then sub order.
  List<UniSquadPlayer> get bench {
    final list = players.where((p) => !p.isStarter).toList();
    list.sort((a, b) {
      final byPos = _posOrder(
        a.player.position,
      ).compareTo(_posOrder(b.player.position));
      if (byPos != 0) return byPos;
      final bySub = (a.subOrder ?? 99).compareTo(b.subOrder ?? 99);
      if (bySub != 0) return bySub;
      return (a.slot ?? 999).compareTo(b.slot ?? 999);
    });
    return list;
  }

  static int _createdKey(UniSquadPlayer p) =>
      p.createdAt?.millisecondsSinceEpoch ?? 0;

  UniSquadPlayer? get captain => players.where((p) => p.isCaptain).firstOrNull;

  UniSquadPlayer? get vice => players.where((p) => p.isVice).firstOrNull;

  factory UniSquad.fromJson(Map<String, dynamic> j) {
    final raw = (j['uni_squad_players'] as List?) ?? const [];
    return UniSquad(
      id: j['id'] as String,
      userId: j['user_id'] as String,
      name: (j['name'] ?? 'My Club') as String,
      bank: _d(j['bank'], 100),
      freeTransfers: _i(j['free_transfers'], 1),
      players: raw
          .map(
            (e) => UniSquadPlayer.fromJson((e as Map).cast<String, dynamic>()),
          )
          .toList(),
    );
  }

  static int _posOrder(String pos) => switch (pos) {
    'GK' => 0,
    'DEF' => 1,
    'MID' => 2,
    'FWD' => 3,
    _ => 4,
  };
}

class UniGameweek {
  final String id;
  final int number;
  final DateTime deadline;
  final bool isFinished;
  final bool isCurrent;
  final bool transfersLocked;

  UniGameweek({
    required this.id,
    required this.number,
    required this.deadline,
    required this.isFinished,
    required this.isCurrent,
    this.transfersLocked = false,
  });

  bool get isOpen =>
      !isFinished && !transfersLocked && deadline.isAfter(DateTime.now());
  bool get isLocked =>
      isFinished || transfersLocked || !deadline.isAfter(DateTime.now());

  /// The gameweek is being played: its deadline has passed but it is not yet
  /// scored. Points read from it are live/provisional.
  bool get isLive => !isFinished && !deadline.isAfter(DateTime.now());

  /// The open transfer window — the next gameweek managers are building for.
  bool get isNextWindow => isCurrent && !isLive && !isFinished;

  factory UniGameweek.fromJson(Map<String, dynamic> j) => UniGameweek(
    id: j['id'] as String,
    number: _i(j['number']),
    deadline: DateTime.parse(j['deadline'] as String).toLocal(),
    isFinished: (j['is_finished'] ?? false) as bool,
    isCurrent: (j['is_current'] ?? false) as bool,
    transfersLocked: (j['transfers_locked'] ?? false) as bool,
  );
}

class UniFixture {
  final String id;
  final String gameweekId;
  final String homeClubId;
  final String awayClubId;
  final DateTime kickoffAt;
  final String venue;
  final String status;
  final int? homeGoals;
  final int? awayGoals;
  final UniClub? homeClub;
  final UniClub? awayClub;
  final String? referee;

  UniFixture({
    required this.id,
    required this.gameweekId,
    required this.homeClubId,
    required this.awayClubId,
    required this.kickoffAt,
    required this.venue,
    required this.status,
    this.homeGoals,
    this.awayGoals,
    this.homeClub,
    this.awayClub,
    this.referee,
  });

  bool get played => homeGoals != null && awayGoals != null;

  factory UniFixture.fromJson(Map<String, dynamic> j) {
    final home = j['home_club'];
    final away = j['away_club'];
    return UniFixture(
      id: j['id'] as String,
      gameweekId: j['gameweek_id'] as String,
      homeClubId: j['home_club_id'] as String,
      awayClubId: j['away_club_id'] as String,
      kickoffAt: DateTime.parse(j['kickoff_at'] as String).toLocal(),
      venue: (j['venue'] ?? '') as String,
      status: (j['status'] ?? 'scheduled') as String,
      homeGoals: j['home_goals'] == null ? null : _i(j['home_goals']),
      awayGoals: j['away_goals'] == null ? null : _i(j['away_goals']),
      homeClub: home is Map<String, dynamic> ? UniClub.fromJson(home) : null,
      awayClub: away is Map<String, dynamic> ? UniClub.fromJson(away) : null,
      referee: j['referee'] as String?,
    );
  }
}

/// A manager's winner prediction for one fixture, plus crowd counts.
/// Purely for fun — it does not affect squad points.
class UniMatchPrediction {
  final String? pick;
  final int homeVotes;
  final int drawVotes;
  final int awayVotes;
  final int total;
  final bool locked;

  const UniMatchPrediction({
    this.pick,
    required this.homeVotes,
    required this.drawVotes,
    required this.awayVotes,
    required this.total,
    required this.locked,
  });

  int votesFor(String pick) => switch (pick) {
    'home' => homeVotes,
    'draw' => drawVotes,
    'away' => awayVotes,
    _ => 0,
  };

  factory UniMatchPrediction.fromJson(Map<String, dynamic> j) =>
      UniMatchPrediction(
        pick: j['pick'] as String?,
        homeVotes: _i(j['home']),
        drawVotes: _i(j['draw']),
        awayVotes: _i(j['away']),
        total: _i(j['total']),
        locked: j['locked'] == true,
      );
}

class UniPlayerStats {
  final String gameweekId;
  final String playerId;
  final int minutes;
  final int goals;
  final int assists;
  final bool cleanSheet;
  final int yellowCards;
  final int redCards;
  final int points;

  UniPlayerStats({
    required this.gameweekId,
    required this.playerId,
    required this.minutes,
    required this.goals,
    required this.assists,
    required this.cleanSheet,
    required this.yellowCards,
    required this.redCards,
    required this.points,
  });

  factory UniPlayerStats.fromJson(Map<String, dynamic> j) => UniPlayerStats(
    gameweekId: j['gameweek_id'] as String,
    playerId: j['player_id'] as String,
    minutes: _i(j['minutes']),
    goals: _i(j['goals']),
    assists: _i(j['assists']),
    cleanSheet: (j['clean_sheet'] ?? false) as bool,
    yellowCards: _i(j['yellow_cards']),
    redCards: _i(j['red_cards']),
    points: _i(j['points']),
  );
}

/// Season aggregates for the transfer market.
class UniPlayerTotals {
  final int points;
  final int goals;
  final int assists;
  final int cleanSheets;
  final int form;

  const UniPlayerTotals({
    this.points = 0,
    this.goals = 0,
    this.assists = 0,
    this.cleanSheets = 0,
    this.form = 0,
  });

  static const empty = UniPlayerTotals();
}

/// League-wide summary for one gameweek.
class UniGwSummary {
  final int managers;
  final double? avgPoints;
  final int? topPoints;

  const UniGwSummary({required this.managers, this.avgPoints, this.topPoints});
}

class UniTransfer {
  final String id;
  final String squadId;
  final String? gameweekId;
  final String? playerOutId;
  final String playerInId;
  final double? priceOut;
  final double priceIn;
  final int pointsHit;
  final DateTime createdAt;

  UniTransfer({
    required this.id,
    required this.squadId,
    this.gameweekId,
    this.playerOutId,
    required this.playerInId,
    this.priceOut,
    required this.priceIn,
    required this.pointsHit,
    required this.createdAt,
  });

  factory UniTransfer.fromJson(Map<String, dynamic> j) => UniTransfer(
    id: j['id'] as String,
    squadId: j['squad_id'] as String,
    gameweekId: j['gameweek_id'] as String?,
    playerOutId: j['player_out_id'] as String?,
    playerInId: j['player_in_id'] as String,
    priceOut: j['price_out'] == null ? null : _d(j['price_out']),
    priceIn: _d(j['price_in']),
    pointsHit: _i(j['points_hit']),
    createdAt: DateTime.parse(j['created_at'] as String),
  );
}

class UniLeague {
  final String id;
  final String name;
  final String code;
  final bool isPrivate;
  final String? ownerId;

  UniLeague({
    required this.id,
    required this.name,
    required this.code,
    required this.isPrivate,
    this.ownerId,
  });

  factory UniLeague.fromJson(Map<String, dynamic> j) => UniLeague(
    id: j['id'] as String,
    name: (j['name'] ?? '') as String,
    code: (j['code'] ?? '') as String,
    isPrivate: (j['is_private'] ?? true) as bool,
    ownerId: j['owner_id'] as String?,
  );
}

class UniLeagueMember {
  final String id;
  final String leagueId;
  final String squadId;
  final DateTime joinedAt;

  UniLeagueMember({
    required this.id,
    required this.leagueId,
    required this.squadId,
    required this.joinedAt,
  });

  factory UniLeagueMember.fromJson(Map<String, dynamic> j) => UniLeagueMember(
    id: j['id'] as String,
    leagueId: j['league_id'] as String,
    squadId: j['squad_id'] as String,
    joinedAt: DateTime.parse(j['joined_at'] as String),
  );
}

class UniStanding {
  final int rank;
  final int rankChange;
  final String squadId;
  final String teamName;
  final int gwPoints;
  final int totalPoints;

  UniStanding({
    required this.rank,
    this.rankChange = 0,
    required this.squadId,
    required this.teamName,
    required this.gwPoints,
    required this.totalPoints,
  });

  factory UniStanding.fromJson(Map<String, dynamic> j) => UniStanding(
    rank: _i(j['rank']),
    rankChange: _i(j['rank_change']),
    squadId: j['squad_id'] as String,
    teamName: (j['team_name'] ?? '') as String,
    gwPoints: _i(j['gw_points']),
    totalPoints: _i(j['total_points']),
  );
}

/// One player in a squad's frozen lineup for a past gameweek
/// (`uni_squad_lineup` RPC — FPL-style immutable picks).
class UniPick {
  final String playerId;
  final bool isStarter;
  final bool isCaptain;
  final bool isVice;
  final int? slot;
  final int? subOrder;
  final double purchasePrice;

  UniPick({
    required this.playerId,
    required this.isStarter,
    required this.isCaptain,
    required this.isVice,
    this.slot,
    this.subOrder,
    required this.purchasePrice,
  });

  factory UniPick.fromJson(Map<String, dynamic> j) => UniPick(
    playerId: j['player_id'] as String,
    isStarter: (j['is_starter'] ?? false) as bool,
    isCaptain: (j['is_captain'] ?? false) as bool,
    isVice: (j['is_vice'] ?? false) as bool,
    slot: j['slot'] == null ? null : _i(j['slot']),
    subOrder: j['sub_order'] == null ? null : _i(j['sub_order']),
    purchasePrice: _d(j['purchase_price']),
  );
}

/// One gameweek a squad has a frozen lineup for, with the points it scored
/// (`uni_squad_weeks` RPC).
class UniSquadWeek {
  final String gameweekId;
  final int number;
  final bool isFinished;
  final int totalPoints;

  /// True once the gameweek has been scored (stored); false means the points
  /// shown are live/provisional while the matches are being played.
  final bool isFinal;

  UniSquadWeek({
    required this.gameweekId,
    required this.number,
    required this.isFinished,
    required this.totalPoints,
    required this.isFinal,
  });

  factory UniSquadWeek.fromJson(Map<String, dynamic> j) => UniSquadWeek(
    gameweekId: j['gameweek_id'] as String,
    number: _i(j['number']),
    isFinished: (j['is_finished'] ?? false) as bool,
    totalPoints: _i(j['total_points']),
    isFinal: (j['is_final'] ?? false) as bool,
  );
}

/// One gameweek's effective lineup for a squad, with auto-substitutions
/// applied (`uni_squad_gameweek` RPC). The pitch is rebuilt from [squad];
/// [basePoints] is the gameweek total before transfer hits.
class UniGwResult {
  final UniSquad squad;
  final int basePoints;
  final int pointsHit;
  final int autoSubs;

  /// True once every fixture in the gameweek has finished, so substitutions
  /// have been evaluated (arrows are meaningful).
  final bool subsApplied;

  UniGwResult({
    required this.squad,
    required this.basePoints,
    required this.pointsHit,
    required this.autoSubs,
    required this.subsApplied,
  });
}

class UniProfile {
  final String id;
  final String username;
  final String displayName;
  final String batch;
  final String role;

  UniProfile({
    required this.id,
    required this.username,
    required this.displayName,
    required this.batch,
    required this.role,
  });

  factory UniProfile.fromJson(Map<String, dynamic> j) => UniProfile(
    id: j['id'] as String,
    username: (j['username'] ?? '') as String,
    displayName: (j['display_name'] ?? '') as String,
    batch: (j['batch'] ?? '') as String,
    role: (j['role'] ?? 'manager') as String,
  );
}

class UniPost {
  final String id;
  final String? title;
  final String body;
  final String? imageUrl;
  final bool isPinned;
  final DateTime createdAt;

  UniPost({
    required this.id,
    this.title,
    required this.body,
    this.imageUrl,
    required this.isPinned,
    required this.createdAt,
  });

  factory UniPost.fromJson(Map<String, dynamic> j) {
    final rawTitle = (j['title'] as String?)?.trim();
    return UniPost(
      id: j['id'] as String,
      title: rawTitle == null || rawTitle.isEmpty ? null : rawTitle,
      body: (j['body'] ?? '') as String,
      imageUrl: j['image_url'] as String?,
      isPinned: (j['is_pinned'] ?? false) as bool,
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
    );
  }
}

// ------------------------------------------------- Notifications (0059)

/// One row of the manager's in-app inbox.
///
/// [kind] is one of `news`, `message`, `goal`, `red_card`, `result`; the server
/// generates the rows (see migration 0059) and the app only reads them and
/// marks them read.
class UniNotification {
  final String id;
  final String kind;
  final String title;
  final String body;
  final String? route;
  final DateTime createdAt;
  final DateTime? readAt;

  UniNotification({
    required this.id,
    required this.kind,
    required this.title,
    this.body = '',
    this.route,
    required this.createdAt,
    this.readAt,
  });

  bool get isRead => readAt != null;

  factory UniNotification.fromJson(Map<String, dynamic> j) => UniNotification(
    id: j['id'] as String,
    kind: (j['kind'] ?? 'news') as String,
    title: (j['title'] ?? '') as String,
    body: (j['body'] ?? '') as String,
    route: j['route'] as String?,
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
    readAt: j['read_at'] == null
        ? null
        : DateTime.parse(j['read_at'] as String).toLocal(),
  );
}

/// The notification kinds, in display order, with their icon.
const List<(String, IconData)> kUniNotificationKinds = [
  ('news', Icons.campaign_outlined),
  ('message', Icons.mark_email_unread_outlined),
  ('goal', Icons.sports_soccer_outlined),
  ('red_card', Icons.style_outlined),
  ('result', Icons.emoji_events_outlined),
  ('price_change', Icons.trending_up_rounded),
  ('update', Icons.system_update_alt_rounded),
];

// ----------------------------------------------------- More > Status (0048)

/// The manager's own line for one gameweek (`uni_manager_status`).
class UniManagerStatus {
  final int gwPoints;
  final int gwRank;
  final int overallPoints;
  final int overallRank;
  final int totalManagers;
  final String teamId;
  final int gwTransfers;
  final int totalTransfers;
  final int freeTransfers;
  final double squadValue;
  final double bank;

  UniManagerStatus({
    required this.gwPoints,
    required this.gwRank,
    required this.overallPoints,
    required this.overallRank,
    required this.totalManagers,
    required this.teamId,
    required this.gwTransfers,
    required this.totalTransfers,
    required this.freeTransfers,
    required this.squadValue,
    required this.bank,
  });

  factory UniManagerStatus.fromJson(Map<String, dynamic> j) => UniManagerStatus(
    gwPoints: _i(j['gw_points']),
    gwRank: _i(j['gw_rank']),
    overallPoints: _i(j['overall_points']),
    overallRank: _i(j['overall_rank']),
    totalManagers: _i(j['total_managers']),
    teamId: (j['team_id'] ?? '') as String,
    gwTransfers: _i(j['gw_transfers']),
    totalTransfers: _i(j['total_transfers']),
    freeTransfers: _i(j['free_transfers']),
    squadValue: _d(j['squad_value'], 0),
    bank: _d(j['bank'], 0),
  );

  double get totalValue => squadValue + bank;
}

/// A player in a player-list card (transfers in/out, top players, news…).
class UniStatusPlayer {
  final String playerId;
  final String name;
  final String position;
  final String clubShort;
  final double price;
  final int count;
  final int number;

  UniStatusPlayer({
    required this.playerId,
    required this.name,
    required this.position,
    required this.clubShort,
    this.price = 0,
    this.count = 0,
    this.number = 0,
  });

  factory UniStatusPlayer.fromJson(Map<String, dynamic> j) => UniStatusPlayer(
    playerId: (j['player_id'] ?? j['id'] ?? '') as String,
    name: (j['player_name'] ?? j['name'] ?? '') as String,
    position: (j['pos'] ?? j['position'] ?? 'MID') as String,
    clubShort: (j['club_short'] ?? '') as String,
    price: _d(j['price']),
    // `cnt` for the transfer trends, `points` for the top-player feed.
    count: _i(j['cnt'] ?? j['points']),
    number: _i(j['number']),
  );

  /// The batch number used to pick the kit colours, from "B30" → 30.
  int? get batch {
    final m = RegExp(r'\d+').firstMatch(clubShort);
    return m == null ? null : int.tryParse(m.group(0)!);
  }
}

/// Most selected / captained / vice-captained label (`uni_gw_hub.kind`).
class UniGwHubEntry {
  final String kind; // selected | captained | vice
  final UniStatusPlayer player;

  UniGwHubEntry({required this.kind, required this.player});

  factory UniGwHubEntry.fromJson(Map<String, dynamic> j) => UniGwHubEntry(
    kind: (j['kind'] ?? '') as String,
    player: UniStatusPlayer.fromJson(j),
  );
}

/// A team's total market value (`uni_squad_values`).
class UniSquadValue {
  final int rank;
  final String squadId;
  final String teamName;
  final double value;

  UniSquadValue({
    required this.rank,
    required this.squadId,
    required this.teamName,
    required this.value,
  });

  factory UniSquadValue.fromJson(Map<String, dynamic> j) => UniSquadValue(
    rank: _i(j['rank']),
    squadId: (j['squad_id'] ?? '') as String,
    teamName: (j['team_name'] ?? '') as String,
    value: _d(j['value']),
  );
}

/// A league ranked by average points (`uni_best_leagues`).
class UniLeagueRank {
  final int rank;
  final String leagueId;
  final String leagueName;
  final double avgPoints;
  final int members;

  UniLeagueRank({
    required this.rank,
    required this.leagueId,
    required this.leagueName,
    required this.avgPoints,
    required this.members,
  });

  factory UniLeagueRank.fromJson(Map<String, dynamic> j) => UniLeagueRank(
    rank: _i(j['rank']),
    leagueId: (j['league_id'] ?? '') as String,
    leagueName: (j['league_name'] ?? '') as String,
    avgPoints: _d(j['avg_points']),
    members: _i(j['members']),
  );
}

/// One member of the Team of the Week (`uni_team_of_week`).
class UniTotwPlayer {
  final String playerId;
  final String name;
  final String position;
  final String clubShort;
  final int points;
  final int slot;

  UniTotwPlayer({
    required this.playerId,
    required this.name,
    required this.position,
    required this.clubShort,
    required this.points,
    required this.slot,
  });

  factory UniTotwPlayer.fromJson(Map<String, dynamic> j) => UniTotwPlayer(
    playerId: (j['player_id'] ?? '') as String,
    name: (j['player_name'] ?? '') as String,
    position: (j['pos'] ?? j['position'] ?? 'MID') as String,
    clubShort: (j['club_short'] ?? '') as String,
    points: _i(j['points']),
    slot: _i(j['slot']),
  );

  int? get batch {
    final m = RegExp(r'\d+').firstMatch(clubShort);
    return m == null ? null : int.tryParse(m.group(0)!);
  }
}

/// Match days of a gameweek (`uni_gameweek_days`).
class UniGwDay {
  final DateTime day;
  final int matches;
  final int played;

  /// finished | provisional | upcoming
  final String status;

  UniGwDay({
    required this.day,
    required this.matches,
    required this.played,
    required this.status,
  });

  factory UniGwDay.fromJson(Map<String, dynamic> j) => UniGwDay(
    day: DateTime.parse(j['day'] as String),
    matches: _i(j['matches']),
    played: _i(j['played']),
    status: (j['status'] ?? 'upcoming') as String,
  );
}

/// Injury news / player availability (`uni_injury_news`).
class UniNewsItem {
  final String playerId;
  final String name;
  final String position;
  final String clubShort;
  final String status;
  final String? news;

  /// Short reason from the admin (`status_note`).
  final String? statusNote;

  /// Expected return gameweek number, when known.
  final int? returnGameweek;

  UniNewsItem({
    required this.playerId,
    required this.name,
    required this.position,
    required this.clubShort,
    required this.status,
    this.news,
    this.statusNote,
    this.returnGameweek,
  });

  factory UniNewsItem.fromJson(Map<String, dynamic> j) => UniNewsItem(
    playerId: (j['player_id'] ?? '') as String,
    name: (j['player_name'] ?? '') as String,
    position: (j['pos'] ?? j['position'] ?? 'MID') as String,
    clubShort: (j['club_short'] ?? '') as String,
    status: (j['status'] ?? 'available') as String,
    news: j['news'] as String?,
    statusNote: j['status_note'] as String?,
    returnGameweek: (j['return_gameweek'] as num?)?.toInt(),
  );

  /// The reason to show under the badge: the admin note, falling back to the
  /// free-text news.
  String? get reason {
    final note = statusNote?.trim();
    if (note != null && note.isNotEmpty) return note;
    final n = news?.trim();
    return (n != null && n.isNotEmpty) ? n : null;
  }
}

// ----------------------------------------------------------------- match layer

/// One fixture's clock/phase and publish lock (`uni_match_state`).
class UniMatchState {
  final String fixtureId;

  /// setup | first | half | second | full
  final String phase;
  final int clock;
  final bool isPublished;

  UniMatchState({
    required this.fixtureId,
    required this.phase,
    required this.clock,
    required this.isPublished,
  });

  bool get started => phase != 'setup';
  bool get finished => phase == 'full';

  factory UniMatchState.fromJson(Map<String, dynamic> j) => UniMatchState(
    fixtureId: j['fixture_id'] as String,
    phase: (j['phase'] ?? 'setup') as String,
    clock: _i(j['clock']),
    isPublished: (j['is_published'] ?? false) as bool,
  );
}

/// A player in one of a fixture's two XIs or benches (`uni_match_lineups`).
class UniMatchLineup {
  final String fixtureId;
  final String clubId;
  final String playerId;
  final bool isStarter;
  final int slot;
  final int? benchOrder;
  final bool isCaptain;
  final UniPlayer? player;

  UniMatchLineup({
    required this.fixtureId,
    required this.clubId,
    required this.playerId,
    required this.isStarter,
    required this.slot,
    this.benchOrder,
    this.isCaptain = false,
    this.player,
  });

  factory UniMatchLineup.fromJson(Map<String, dynamic> j) {
    final p = j['player'];
    return UniMatchLineup(
      fixtureId: j['fixture_id'] as String,
      clubId: j['club_id'] as String,
      playerId: j['player_id'] as String,
      isStarter: (j['is_starter'] ?? true) as bool,
      slot: _i(j['slot']),
      benchOrder: j['bench_order'] == null ? null : _i(j['bench_order']),
      isCaptain: (j['is_captain'] ?? false) as bool,
      player: p is Map<String, dynamic> ? UniPlayer.fromJson(p) : null,
    );
  }
}

/// A single timeline event (`uni_match_events`).
class UniMatchEvent {
  final String id;
  final String
  kind; // goal | owngoal | yellow | yellow2 | red | sub | penmiss | pensave | save | mom
  final String clubId;
  final String? playerId;
  final String? assistPlayerId;
  final String? subInPlayerId;
  final int period; // 1 | 2
  final int clock; // displayed minute (may exceed 45/90 for stoppage)
  final int minute; // scaled match minute (each half = 45)
  final UniPlayer? player;
  final UniPlayer? assist;
  final UniPlayer? subIn;

  UniMatchEvent({
    required this.id,
    required this.kind,
    required this.clubId,
    this.playerId,
    this.assistPlayerId,
    this.subInPlayerId,
    required this.period,
    required this.clock,
    required this.minute,
    this.player,
    this.assist,
    this.subIn,
  });

  bool get isGoal => kind == 'goal';
  bool get isOwnGoal => kind == 'owngoal';
  bool get isCard => kind == 'yellow' || kind == 'yellow2' || kind == 'red';
  bool get isSub => kind == 'sub';
  bool get isSentOff => kind == 'red' || kind == 'yellow2';

  /// Scoring contribution of this event, from "Rules & scoring". Null means
  /// the event is a fact only (no points category in this game).
  int? get points {
    switch (kind) {
      case 'goal':
        switch (player?.position) {
          case 'GK':
          case 'DEF':
            return 6;
          case 'MID':
            return 5;
          default:
            return 4;
        }
      case 'yellow':
        return -1;
      case 'red':
      case 'yellow2':
        return -3;
      default:
        return null;
    }
  }

  /// The label as shown on the match clock: "45+3'" for stoppage, else "23'".
  String get clockLabel {
    if (period == 1 && clock > 45) return "45+${clock - 45}'";
    if (period == 2 && clock > 90) return "90+${clock - 90}'";
    return "$minute'";
  }

  factory UniMatchEvent.fromJson(Map<String, dynamic> j) {
    UniPlayer? player(dynamic v) =>
        v is Map<String, dynamic> ? UniPlayer.fromJson(v) : null;
    return UniMatchEvent(
      id: j['id'] as String,
      kind: (j['kind'] ?? 'goal') as String,
      clubId: j['club_id'] as String,
      playerId: j['player_id'] as String?,
      assistPlayerId: j['assist_player_id'] as String?,
      subInPlayerId: j['sub_in_player_id'] as String?,
      period: _i(j['period'], 1),
      clock: _i(j['clock']),
      minute: _i(j['minute']),
      player: player(j['player']),
      assist: player(j['assist']),
      subIn: player(j['sub_in']),
    );
  }
}
