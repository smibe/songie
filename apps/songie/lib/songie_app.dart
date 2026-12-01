import 'package:flutter/material.dart';

import 'auth/songie_auth_service.dart';
import 'data/firestore_room_repository.dart';
import 'data/membership_repository.dart';
import 'data/song_repository.dart';
import 'screens/home_screen.dart';
import 'settings/songie_settings.dart';

class SongieApp extends StatelessWidget {
  const SongieApp({
    required this.settings,
    required this.authService,
    required this.songRepository,
    required this.membershipRepository,
    required this.roomRepository,
    super.key,
  });

  final SongieSettings settings;
  final SongieAuthService authService;
  final SongRepository songRepository;
  final FirestoreMembershipRepository membershipRepository;
  final FirestoreRoomRepository roomRepository;

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    const seedColor = Color(0xFF505050);
    final foreground =
        isDark ? const Color(0xFFECECEC) : const Color(0xFF202020);

    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: seedColor,
        brightness: brightness,
      ),
      scaffoldBackgroundColor:
          isDark ? const Color(0xFF121416) : const Color(0xFFFAFAFA),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? const Color(0xFF1C1F22) : Colors.white,
        foregroundColor: foreground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      dividerColor:
          isDark ? const Color(0xFF35393D) : const Color(0xFFE5E5E5),
      textTheme: (isDark ? ThemeData.dark() : ThemeData.light())
          .textTheme
          .apply(bodyColor: foreground, displayColor: foreground),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: settings,
      builder: (context, _) {
        return MaterialApp(
          title: 'Songie',
          debugShowCheckedModeBanner: false,
          theme: _buildTheme(Brightness.light),
          darkTheme: _buildTheme(Brightness.dark),
          themeMode: settings.themeMode,
          home: HomeScreen(
            settings: settings,
            authService: authService,
            songRepository: songRepository,
            membershipRepository: membershipRepository,
            roomRepository: roomRepository,
          ),
        );
      },
    );
  }
}
