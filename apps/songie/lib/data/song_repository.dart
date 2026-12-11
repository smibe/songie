import 'song.dart';
import 'song_access.dart';

/// Source of the published songs visible to the current access level.
abstract interface class SongRepository {
  /// Emits the songs the given access level is allowed to read.
  ///
  /// Firestore rules remain authoritative; this parameter only selects a
  /// query whose filters satisfy those rules.
  Stream<List<SongieSong>> watchPublishedSongs({
    required SongCatalogAccess access,
  });

  /// Creates a new song in the shared catalog. Firestore rules restrict this
  /// operation to active administrators.
  Future<void> createSong({
    required String title,
    required String artist,
    required String key,
    required String chordPro,
    required bool published,
    required SongVisibility visibility,
  });

  /// Updates a song's catalog metadata without rewriting its ChordPro source.
  Future<void> updateSong({
    required String id,
    required String title,
    required String artist,
    required SongVisibility visibility,
  });

  /// Watches the current user's private song preferences, keyed by song ID.
  Stream<Map<String, SongPreference>> watchMySongPreferences({
    required String uid,
  });

  /// Sets or clears the current user's 1–5 star rating for a song.
  Future<void> setMySongRating({
    required String uid,
    required String songId,
    required int? rating,
  });

  /// Adds or removes a song from the current user's hidden list.
  Future<void> setMySongHidden({
    required String uid,
    required String songId,
    required bool hidden,
  });

  /// Stores the current user's preferred transposition for one song.
  Future<void> setMySongTransposition({
    required String uid,
    required String songId,
    required int semitones,
  });

  /// Permanently removes a song from the shared catalog.
  Future<void> deleteSong({required String id});
}
