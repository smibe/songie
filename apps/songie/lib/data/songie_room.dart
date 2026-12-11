import 'package:cloud_firestore/cloud_firestore.dart';

/// A live Songie room used to coordinate a group singing session.
class SongieRoom {
  const SongieRoom({
    required this.id,
    required this.name,
    required this.ownerUid,
    required this.ownerName,
    required this.status,
    required this.participantUids,
    required this.currentSongId,
    required this.currentSongTitle,
    required this.currentSongArtist,
    required this.selectedByUid,
    required this.selectedByName,
    required this.selectedAt,
    this.transpositionSemitones = 0,
    this.adminUids = const [],
  });

  factory SongieRoom.fromFirestore({
    required String id,
    required Map<String, dynamic> data,
  }) {
    final participantValues = data['participantUids'];
    return SongieRoom(
      id: id,
      name: data['name'] is String ? data['name'] as String : 'Songie-Raum',
      ownerUid: data['ownerUid'] is String ? data['ownerUid'] as String : '',
      ownerName: data['ownerName'] is String ? data['ownerName'] as String : '',
      status: data['status'] is String ? data['status'] as String : 'closed',
      participantUids: participantValues is List
          ? participantValues.whereType<String>().toList(growable: false)
          : const [],
      currentSongId: data['currentSongId'] is String
          ? data['currentSongId'] as String
          : null,
      currentSongTitle: data['currentSongTitle'] is String
          ? data['currentSongTitle'] as String
          : null,
      currentSongArtist: data['currentSongArtist'] is String
          ? data['currentSongArtist'] as String
          : null,
      selectedByUid: data['selectedByUid'] is String
          ? data['selectedByUid'] as String
          : null,
      selectedByName: data['selectedByName'] is String
          ? data['selectedByName'] as String
          : null,
      selectedAt: _asDateTime(data['selectedAt']),
      adminUids: data['adminUids'] is List
          ? (data['adminUids'] as List).whereType<String>().toList(growable: false)
          : const [],
      transpositionSemitones: data['transpositionSemitones'] is num
          ? (data['transpositionSemitones'] as num)
              .toInt()
              .clamp(-11, 11)
              .toInt()
          : 0,
    );
  }

  final String id;
  final String name;
  final String ownerUid;
  final String ownerName;
  final String status;
  final List<String> participantUids;
  final String? currentSongId;
  final String? currentSongTitle;
  final String? currentSongArtist;
  final String? selectedByUid;
  final String? selectedByName;
  final DateTime? selectedAt;
  final int transpositionSemitones;
  final List<String> adminUids;

  bool get isActive => status == 'active';

  bool isOwner(String uid) => ownerUid == uid;

  bool isAdmin(String uid) => adminUids.contains(uid);

  bool canManage(String uid) => isOwner(uid) || isAdmin(uid);
}

class SongieRoomQueueEntry {
  const SongieRoomQueueEntry({
    required this.songId,
    required this.requestedByName,
    required this.position,
    required this.voterUids,
  });

  factory SongieRoomQueueEntry.fromFirestore({
    required String songId,
    required Map<String, dynamic> data,
  }) {
    final voters = data['voterUids'];
    return SongieRoomQueueEntry(
      songId: songId,
      requestedByName: data['requestedByName'] is String
          ? data['requestedByName'] as String
          : '',
      position: _asDateTime(data['position']),
      voterUids: voters is List
          ? voters.whereType<String>().toList(growable: false)
          : const [],
    );
  }

  final String songId;
  final String requestedByName;
  final DateTime? position;
  final List<String> voterUids;

  bool hasVoted(String uid) => voterUids.contains(uid);
}

/// A participant's own room membership and acknowledgement state.
class SongieRoomParticipant {
  const SongieRoomParticipant({
    required this.uid,
    required this.displayName,
    required this.email,
    required this.role,
    required this.openedSongId,
    required this.lastOpenedSongAt,
  });

  factory SongieRoomParticipant.fromFirestore({
    required String uid,
    required Map<String, dynamic> data,
  }) {
    return SongieRoomParticipant(
      uid: uid,
      displayName:
          data['displayName'] is String ? data['displayName'] as String : '',
      email: data['email'] is String ? data['email'] as String : '',
      role: data['role'] is String ? data['role'] as String : 'member',
      openedSongId: data['openedSongId'] is String
          ? data['openedSongId'] as String
          : null,
      lastOpenedSongAt: _asDateTime(data['lastOpenedSongAt']),
    );
  }

  final String uid;
  final String displayName;
  final String email;
  final String role;
  final String? openedSongId;
  final DateTime? lastOpenedSongAt;

  bool hasOpened(String? songId, DateTime? selectedAt) {
    if (songId == null || openedSongId != songId) return false;
    if (selectedAt == null) return lastOpenedSongAt != null;
    final openedAt = lastOpenedSongAt;
    return openedAt != null && !openedAt.isBefore(selectedAt);
  }
}

DateTime? _asDateTime(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}
