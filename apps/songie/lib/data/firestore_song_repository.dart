import 'package:cloud_firestore/cloud_firestore.dart';

import 'song.dart';
import 'song_access.dart';
import 'song_repository.dart';

/// Firestore-backed implementation of the shared song catalog.
class FirestoreSongRepository implements SongRepository {
  FirestoreSongRepository(this._firestore);

  static const collectionName = 'songs';

  final FirebaseFirestore _firestore;

  @override
  Future<void> createSong({
    required String title,
    required String artist,
    required String key,
    required String chordPro,
    required bool published,
    required SongVisibility visibility,
  }) async {
    final slugTitle = _songTitleSearchValue(title);
    final documentId = slugTitle
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');

    if (documentId.isEmpty) {
      throw ArgumentError.value(
        title,
        'title',
        'Aus dem Liedtitel lässt sich keine gültige Dokument-ID bilden.',
      );
    }
    if (chordPro.trim().isEmpty) {
      throw ArgumentError.value(
        chordPro,
        'chordPro',
        'Die ChordPro-Quelle darf nicht leer sein.',
      );
    }

    final document = _firestore.collection(collectionName).doc(documentId);
    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(document);
      if (existing.exists) {
        throw StateError('A song with this title already exists.');
      }

      final now = FieldValue.serverTimestamp();
      transaction.set(document, {
        'title': title.trim(),
        'artist': artist.trim(),
        'key': key.trim(),
        'chordPro': chordPro,
        'titleSearch': slugTitle,
        'published': published,
        'visibility': visibility.firestoreValue,
        'schemaVersion': 1,
        'createdAt': now,
        'updatedAt': now,
      });
    });
  }


  @override
  Future<void> updateSong({
    required String id,
    required String title,
    required String artist,
    required SongVisibility visibility,
  }) async {
    final normalizedTitle = title.trim();
    if (normalizedTitle.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Song title cannot be empty.');
    }

    await _firestore.collection(collectionName).doc(id).update({
      'title': normalizedTitle,
      'artist': artist.trim(),
      'titleSearch': _songTitleSearchValue(normalizedTitle),
      'visibility': visibility.firestoreValue,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteSong({required String id}) {
    return _firestore.collection(collectionName).doc(id).delete();
  }

  @override
  Stream<List<SongieSong>> watchPublishedSongs({
    required SongCatalogAccess access,
  }) {
    final visibleValues = switch (access) {
      SongCatalogAccess.public => const ['public'],
      SongCatalogAccess.friend => const ['public', 'friends'],
      SongCatalogAccess.admin => const ['public', 'friends', 'private'],
    };

    Query<Map<String, dynamic>> query = _firestore
        .collection(collectionName)
        .where('visibility', whereIn: visibleValues);

    if (access != SongCatalogAccess.admin) {
      query = query.where('published', isEqualTo: true);
    }

    return query.orderBy('titleSearch')
        .snapshots()
        .map((snapshot) => snapshot.docs.map((document) {
              return SongieSong.fromFirestore(
                id: document.id,
                data: document.data(),
              );
            }).toList(growable: false));
  }
}

String _songTitleSearchValue(String title) {
  return title.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll('ä', 'a')
      .replaceAll('ö', 'o')
      .replaceAll('ü', 'u')
      .replaceAll('ß', 'ss');
}
