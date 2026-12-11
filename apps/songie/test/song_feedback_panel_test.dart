import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:songie/data/song.dart';
import 'package:songie/data/song_access.dart';
import 'package:songie/data/song_repository.dart';
import 'package:songie/screens/song_reader_content.dart';

void main() {
  test('SongPreference reads personal transposition', () {
    final preference = SongPreference.fromFirestore({
      'transpositionSemitones': 3,
    });
    expect(preference.transpositionSemitones, 3);
  });

  test('SongPreference reads valid personal rating and hidden state', () {
    final preference = SongPreference.fromFirestore({
      'rating': 4,
      'hidden': true,
      'transpositionSemitones': -3,
    });

    expect(preference.rating, 4);
    expect(preference.hidden, isTrue);
    expect(preference.transpositionSemitones, -3);
  });

  test('SongPreference ignores ratings outside the one-to-five range', () {
    final preference = SongPreference.fromFirestore({
      'rating': 6,
      'hidden': false,
    });

    expect(preference.rating, isNull);
    expect(preference.hidden, isFalse);
  });

  testWidgets('shows community rating and stores personal choices', (
    tester,
  ) async {
    final song = SongieSong.fromFirestore(
      id: 'song-1',
      data: {
        'title': 'Mein Lied',
        'artist': 'Interpret',
        'key': 'C',
        'chordPro': '{title: Mein Lied}\n{artist: Interpret}\n[C]Hallo\n',
        'ratingCount': 2,
        'ratingSum': 9,
      },
    );
    final repository = _FakeSongRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SongFeedbackPanel(
            song: song,
            songRepository: repository,
            userId: 'user-1',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('4,5 von 5 · 2 Bewertungen'), findsOneWidget);

    await tester.tap(find.byTooltip('4 Sterne'));
    await tester.pumpAndSettle();
    expect(repository.savedRating, 4);

    await tester.tap(find.byTooltip('Aus meiner Sammlung ausblenden'));
    await tester.pumpAndSettle();
    expect(repository.savedHidden, isTrue);
  });
}

class _FakeSongRepository implements SongRepository {
  int? savedRating;
  bool? savedHidden;
  int? savedTransposition;

  @override
  Future<void> createSong({
    required String title,
    required String artist,
    required String key,
    required String chordPro,
    required bool published,
    required SongVisibility visibility,
  }) async {}

  @override
  Future<void> updateSong({
    required String id,
    required String title,
    required String artist,
    required SongVisibility visibility,
  }) async {}

  @override
  Future<void> deleteSong({required String id}) async {}

  @override
  Stream<List<SongieSong>> watchPublishedSongs({
    required SongCatalogAccess access,
  }) =>
      const Stream.empty();

  @override
  Stream<Map<String, SongPreference>> watchMySongPreferences({
    required String uid,
  }) =>
      Stream.value(const <String, SongPreference>{});

  @override
  Future<void> setMySongRating({
    required String uid,
    required String songId,
    required int? rating,
  }) async {
    savedRating = rating;
  }

  @override
  Future<void> setMySongTransposition({
    required String uid,
    required String songId,
    required int semitones,
  }) async {
    savedTransposition = semitones;
  }

  @override
  Future<void> setMySongHidden({
    required String uid,
    required String songId,
    required bool hidden,
  }) async {
    savedHidden = hidden;
  }
}
