 import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songie/data/songie_room.dart';

void main() {
  group('SongieRoom', () {
    test('parses an active room with its current song', () {
      final room = SongieRoom.fromFirestore(
        id: 'ABCD2345',
        data: {
          'name': 'Campfire songs',
          'ownerUid': 'owner-1',
          'ownerName': 'Alex',
          'status': 'active',
          'participantUids': ['owner-1', 'friend-1'],
          'currentSongId': 'morning-light',
          'currentSongTitle': 'Morning Light',
          'currentSongArtist': 'Songie Demo',
          'selectedByUid': 'owner-1',
          'selectedByName': 'Alex',
          'selectedAt': Timestamp.fromDate(DateTime(2026, 11, 15, 11)),
          'transpositionSemitones': 2,
        },
      );

      expect(room.id, 'ABCD2345');
      expect(room.name, 'Campfire songs');
      expect(room.isActive, isTrue);
      expect(room.isOwner('owner-1'), isTrue);
      expect(room.isOwner('friend-1'), isFalse);
      expect(room.participantUids, ['owner-1', 'friend-1']);
      expect(room.currentSongId, 'morning-light');
      expect(room.currentSongTitle, 'Morning Light');
      expect(room.selectedAt, DateTime(2026, 11, 15, 11));
      expect(room.transpositionSemitones, 2);
    });

    test('treats unknown room status as closed', () {
      final room = SongieRoom.fromFirestore(
        id: 'ABCD2345',
        data: {
          'name': 'Old room',
          'status': 'unexpected',
        },
      );

      expect(room.isActive, isFalse);
      expect(room.participantUids, isEmpty);
    });
  });

  group('SongieRoomQueueEntry', () {
    test('parses queue position and votes', () {
      final position = DateTime(2026, 11, 27, 12);
      final entry = SongieRoomQueueEntry.fromFirestore(
        songId: 'morning-light',
        data: {
          'requestedByName': 'Sam',
          'position': Timestamp.fromDate(position),
          'voterUids': ['friend-1', 'friend-2'],
        },
      );

      expect(entry.songId, 'morning-light');
      expect(entry.requestedByName, 'Sam');
      expect(entry.position, position);
      expect(entry.hasVoted('friend-1'), isTrue);
      expect(entry.hasVoted('friend-3'), isFalse);
    });
  });

  group('SongieRoomParticipant', () {
    test('tracks whether a participant opened the current song', () {
      final participant = SongieRoomParticipant.fromFirestore(
        uid: 'friend-1',
        data: {
          'displayName': 'Sam',
          'email': 'sam@example.com',
          'role': 'member',
          'openedSongId': 'morning-light',
          'lastOpenedSongAt': Timestamp.fromDate(DateTime(2026, 11, 15, 12)),
        },
      );
      final selectedAt = DateTime(2026, 11, 15, 11);

      expect(participant.displayName, 'Sam');
      expect(participant.hasOpened('morning-light', selectedAt), isTrue);
      expect(
        participant.hasOpened(
          'morning-light',
          DateTime(2026, 11, 15, 13),
        ),
        isFalse,
      );
      expect(participant.hasOpened('quiet-river', selectedAt), isFalse);
      expect(participant.hasOpened(null, selectedAt), isFalse);
    });
  });
}
