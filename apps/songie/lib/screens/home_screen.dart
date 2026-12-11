import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../auth/songie_auth_service.dart';
import '../data/firestore_room_repository.dart';
import '../data/membership_repository.dart';
import '../data/song.dart';
import '../data/song_access.dart';
import '../data/song_repository.dart';
import '../data/songie_room.dart';
import '../settings/songie_settings.dart';
import 'member_management_screen.dart';
import 'profile_setup_screen.dart';
import 'rooms_screen.dart';
import 'settings_screen.dart';
import 'sign_in_screen.dart';
import 'song_import_screen.dart';
import 'song_management_screen.dart';
import 'song_reader_content.dart';
import 'song_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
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

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Stream<List<SongieSong>> _songsStream;
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<SongieMembership?>? _membershipSubscription;
  StreamSubscription<List<SongieRoom>>? _roomsSubscription;
  String? _roomsSubscriptionUid;
  final Map<String, String> _roomSuggestionKeys = {};
  final Map<String, SongieRoom> _pendingRoomSuggestions = {};
  String? _shownRoomSuggestionKey;
  bool _openingRoomSuggestion = false;

  User? _user;
  SongieMembership? _membership;
  bool _membershipLoading = false;
  String? _membershipError;
  SongCatalogAccess _catalogAccess = SongCatalogAccess.public;
  String? _selectedSongId;
  String? _pendingRoomCode;
  bool _pendingRoomNavigationStarted = false;

  @override
  void initState() {
    super.initState();
    _pendingRoomCode = kIsWeb ? Uri.base.queryParameters['room'] : null;
    unawaited(_loadPendingRoomCode());
    _songsStream = widget.songRepository.watchPublishedSongs(
      access: SongCatalogAccess.public,
    );
    _authSubscription = widget.authService.authStateChanges.listen(
      _onAuthStateChanged,
    );
  }

  void _setCatalogAccess(SongCatalogAccess access) {
    if (_catalogAccess == access) return;
    _catalogAccess = access;
    _songsStream = widget.songRepository.watchPublishedSongs(access: access);
    _selectedSongId = null;
  }

  void _onAuthStateChanged(User? user) {
    unawaited(_membershipSubscription?.cancel());
    unawaited(_roomsSubscription?.cancel());
    _roomsSubscription = null;
    _roomsSubscriptionUid = null;
    _roomSuggestionKeys.clear();
    _clearRoomSuggestions();
    if (!mounted) return;

    setState(() {
      _user = user;
      _membership = null;
      _membershipLoading = user != null;
      _membershipError = null;
      _setCatalogAccess(SongCatalogAccess.public);
    });

    if (user == null) return;

    _membershipSubscription = widget.membershipRepository
        .watchMembership(user.uid)
        .listen(
      (membership) {
        if (!mounted) return;
        setState(() {
          _membership = membership;
          _membershipLoading = false;
          _membershipError = null;
          _setCatalogAccess(
            membership?.catalogAccess ?? SongCatalogAccess.public,
          );
        });
        _openPendingRoomIfReady(membership);
        _updateRoomsSubscription(membership);
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _membershipError = error.toString();
          _membershipLoading = false;
          _setCatalogAccess(SongCatalogAccess.public);
        });
        _updateRoomsSubscription(null);
      },
    );
  }

  void _updateRoomsSubscription(SongieMembership? membership) {
    final user = _user;
    final canWatch = user != null &&
        membership?.active == true &&
        (membership?.role == SongieMemberRole.friend ||
            membership?.role == SongieMemberRole.admin) &&
        membership!.displayName.trim().isNotEmpty;

    if (!canWatch) {
      unawaited(_roomsSubscription?.cancel());
      _roomsSubscription = null;
      _roomsSubscriptionUid = null;
      _roomSuggestionKeys.clear();
      _clearRoomSuggestions();
      return;
    }

    if (_roomsSubscriptionUid == user.uid) return;

    unawaited(_roomsSubscription?.cancel());
    _roomsSubscriptionUid = user.uid;
    _roomSuggestionKeys.clear();
    _roomsSubscription = widget.roomRepository
        .watchMyRooms(user.uid)
        .listen(
      (rooms) => _onMyRoomsChanged(user.uid, rooms),
      onError: (Object error) {
        debugPrint('Could not watch room suggestions: $error');
        if (_roomsSubscriptionUid == user.uid) {
          _roomsSubscriptionUid = null;
          _roomsSubscription = null;
          _roomSuggestionKeys.clear();
          _clearRoomSuggestions();
        }
      },
    );
  }

  void _onMyRoomsChanged(String uid, List<SongieRoom> rooms) {
    if (!mounted || _roomsSubscriptionUid != uid || _user?.uid != uid) {
      return;
    }

    final activeRoomIds = rooms.map((room) => room.id).toSet();
    _roomSuggestionKeys.removeWhere(
      (roomId, _) => !activeRoomIds.contains(roomId),
    );
    _pendingRoomSuggestions.removeWhere(
      (roomId, _) => !activeRoomIds.contains(roomId),
    );

    for (final room in rooms) {
      final songId = room.currentSongId;
      final suggestionKey = songId == null
          ? ''
          : '$songId:${room.selectedAt?.microsecondsSinceEpoch ?? 0}';
      final previousKey = _roomSuggestionKeys[room.id];
      _roomSuggestionKeys[room.id] = suggestionKey;
      if (previousKey != suggestionKey) {
        _pendingRoomSuggestions.remove(room.id);
      }

      // The first snapshot establishes the baseline for rooms that the user
      // already belongs to. Only later changes are new suggestions.
      if (previousKey == null ||
          previousKey == suggestionKey ||
          suggestionKey.isEmpty ||
          room.selectedByUid == uid) {
        continue;
      }

      _pendingRoomSuggestions[room.id] = room;
    }
    _refreshRoomSuggestionBanner();
  }

  void _clearRoomSuggestions() {
    _pendingRoomSuggestions.clear();
    if (mounted) _refreshRoomSuggestionBanner();
  }

  void _refreshRoomSuggestionBanner() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final room = _pendingRoomSuggestions.values.firstOrNull;
      final key =
          room == null ? null : '${room.id}:${_roomSuggestionKeys[room.id]}';
      if (key == _shownRoomSuggestionKey) return;
      if (_shownRoomSuggestionKey != null) {
        messenger.removeCurrentMaterialBanner();
      }
      _shownRoomSuggestionKey = key;
      if (room == null) return;
      final songTitle = room.currentSongTitle ?? 'ein Lied';
      final suggester = room.selectedByName ?? room.ownerName;
      messenger.showMaterialBanner(
        MaterialBanner(
          content: Text('$suggester hat $songTitle in ${room.name} vorgeschlagen.'),
          actions: [
            TextButton(
              onPressed: () => _dismissRoomSuggestion(room),
              child: const Text('Ausblenden'),
            ),
            TextButton(
              onPressed: () => unawaited(_openRoomSuggestion(room)),
              child: const Text('Lied öffnen'),
            ),
          ],
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _dismissRoomSuggestion(SongieRoom room) {
    if (!identical(_pendingRoomSuggestions[room.id], room)) return;
    _pendingRoomSuggestions.remove(room.id);
    _refreshRoomSuggestionBanner();
  }

  Future<void> _openRoomSuggestion(SongieRoom room) async {
    final uid = _user?.uid;
    final songId = room.currentSongId;
    if (_openingRoomSuggestion || uid == null || songId == null) return;
    _openingRoomSuggestion = true;
    try {
      final songs = await widget.songRepository
          .watchPublishedSongs(access: SongCatalogAccess.friend)
          .first;
      final song =
          songs.where((candidate) => candidate.id == songId).firstOrNull;
      if (song == null) throw StateError('Dieses Lied ist nicht mehr verfügbar.');
      if (!mounted ||
          _user?.uid != uid ||
          !identical(_pendingRoomSuggestions[room.id], room)) {
        return;
      }
      await widget.roomRepository.markSongOpened(
        roomCode: room.id,
        uid: uid,
        songId: songId,
      );
      if (!mounted ||
          _user?.uid != uid ||
          !identical(_pendingRoomSuggestions[room.id], room)) {
        return;
      }
      _dismissRoomSuggestion(room);
      unawaited(
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => SongScreen(
              song: song,
              settings: widget.settings,
              songRepository: widget.songRepository,
              userId: uid,
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted && _user?.uid == uid) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Das Lied konnte nicht geöffnet werden: $error')),
        );
      }
    } finally {
      _openingRoomSuggestion = false;
    }
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    unawaited(_membershipSubscription?.cancel());
    unawaited(_roomsSubscription?.cancel());
    super.dispose();
  }

  void _subscribeToCatalog() {
    _songsStream = widget.songRepository.watchPublishedSongs(
      access: _catalogAccess,
    );
  }

  void _retryCatalog() {
    setState(_subscribeToCatalog);
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(settings: widget.settings),
      ),
    );
  }

  Future<void> _openSongImport() async {
    if (_membership?.catalogAccess != SongCatalogAccess.admin) return;

    final imported = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => SongImportScreen(
          settings: widget.settings,
          songRepository: widget.songRepository,
        ),
      ),
    );

    if (imported == true && mounted) {
      setState(_subscribeToCatalog);
    }
  }

  void _openSongManagement() {
    if (_membership?.catalogAccess != SongCatalogAccess.admin) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SongManagementScreen(
          songRepository: widget.songRepository,
        ),
      ),
    );
  }

  void _openSignIn() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SignInScreen(authService: widget.authService),
      ),
    );
  }

  bool get _canJoinRooms =>
      _user != null &&
      _membership?.active == true &&
      (_membership?.role == SongieMemberRole.friend ||
          _membership?.role == SongieMemberRole.admin) &&
      _membership!.displayName.trim().isNotEmpty;

  Future<void> _loadPendingRoomCode() async {
    try {
      final savedCode = await widget.authService.loadPendingRoomCode();
      if (!mounted || savedCode == null || savedCode.trim().isEmpty) return;
      setState(() {
        _pendingRoomCode ??= savedCode;
      });
      _openPendingRoomIfReady(_membership);
    } catch (error) {
      debugPrint('Could not load saved room invitation: $error');
    }
  }

  void _openRooms({String? initialJoinCode}) {
    if (!_canJoinRooms || _user == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RoomsScreen(
          roomRepository: widget.roomRepository,
          songRepository: widget.songRepository,
          settings: widget.settings,
          uid: _user!.uid,
          displayName: _membership!.displayName,
          email: _membership!.email,
          initialJoinCode: initialJoinCode,
          onInvitationJoined: widget.authService.clearPendingRoomCode,
        ),
      ),
    );
  }

  void _openPendingRoomIfReady(SongieMembership? membership) {
    final code = _pendingRoomCode;
    if (code == null ||
        code.trim().isEmpty ||
        _pendingRoomNavigationStarted ||
        membership == null ||
        !membership.active ||
        membership.role == SongieMemberRole.none ||
        membership.displayName.trim().isEmpty ||
        _user == null) {
      return;
    }

    _pendingRoomNavigationStarted = true;
    _pendingRoomCode = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openRooms(initialJoinCode: code);
    });
  }

  void _openMemberManagement() {
    if (_membership?.catalogAccess != SongCatalogAccess.admin ||
        _user == null) {
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemberManagementScreen(
          membershipRepository: widget.membershipRepository,
          currentUid: _user!.uid,
        ),
      ),
    );
  }

  bool get _needsProfileSetup =>
      _user != null &&
      !_membershipLoading &&
      _membershipError == null &&
      (_membership == null || _membership!.displayName.trim().isEmpty);

  void _selectSong(SongieSong song, {required bool wideLayout}) {
    if (wideLayout) {
      setState(() => _selectedSongId = song.id);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SongScreen(
          song: song,
          settings: widget.settings,
          songRepository: widget.songRepository,
          userId: _user?.uid,
        ),
      ),
    );
  }

  void _openPerformanceMode(SongieSong song) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PerformanceScreen(song: song, settings: widget.settings),
      ),
    );
  }

  Future<void> _handleAccountAction(String action) async {
    if (action == 'signOut') {
      await widget.authService.signOut();
    }
  }

  Widget _buildAccountAction() {
    if (_user == null) {
      if (!kIsWeb) return const SizedBox.shrink();
      return TextButton.icon(
        onPressed: _openSignIn,
        icon: const Icon(Icons.login),
        label: const Text('Anmelden'),
      );
    }

    final accountLabel = _membershipLoading
        ? 'Zugriff wird überprüft …'
        : switch (_membership?.catalogAccess) {
            SongCatalogAccess.admin => 'Administrator',
            SongCatalogAccess.friend => 'Freund',
            _ => 'Kein Zugriff auf den Liederkatalog',
          };

    return PopupMenuButton<String>(
      tooltip: _user!.email ?? 'Konto',
      onSelected: _handleAccountAction,
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_membership?.displayName.isNotEmpty == true)
                Text(
                  _membership!.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              Text(_user!.email ?? 'Angemeldet'),
              const SizedBox(height: 4),
              Text(
                accountLabel,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'signOut',
          child: Text('Abmelden'),
        ),
      ],
      icon: const Icon(Icons.account_circle_outlined),
    );
  }

  Widget? _buildRoomInviteNotice() {
    if (_pendingRoomCode == null ||
        _pendingRoomCode!.trim().isEmpty ||
        _user != null) {
      return null;
    }

    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.groups_outlined),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Du hast eine Einladung zu einem Songie-Raum. Melde dich an, um beizutreten.',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget? _buildMembershipNotice() {
    if (_user == null || _membershipLoading) return null;
    if (_membership?.active == true &&
        _membership?.role != SongieMemberRole.none) {
      return null;
    }

    final message = _membershipError == null
        ? (_pendingRoomCode != null
            ? 'Du hast eine Raumeinladung, aber dieses Konto hat noch keinen Zugriff auf Räume. Bitte einen Administrator, dir die Rolle „Freund“ oder „Admin“ zuzuweisen. Die Einladung bleibt erhalten.'
            : 'Dein Konto hat noch keinen Zugriff auf den Songie-Liederkatalog. Ein Administrator kann dir die Rolle „Freund“ oder „Admin“ zuweisen.')
        : 'Der Songie-Zugriff konnte nicht geprüft werden: $_membershipError';

    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.info_outline, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Songie'),
        actions: [
          _buildAccountAction(),
          if (_canJoinRooms)
            IconButton(
              tooltip: 'Räume',
              onPressed: _openRooms,
              icon: const Icon(Icons.groups_outlined),
            ),
          if (_membership?.catalogAccess == SongCatalogAccess.admin)
            PopupMenuButton<String>(
              tooltip: 'Verwaltung',
              onSelected: (action) {
                if (action == 'import') {
                  unawaited(_openSongImport());
                } else if (action == 'members') {
                  _openMemberManagement();
                } else if (action == 'songs') {
                  _openSongManagement();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem<String>(
                  value: 'import',
                  child: Row(
                    children: [
                      Icon(Icons.library_add_outlined),
                      SizedBox(width: 12),
                      Text('Lied importieren'),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'songs',
                  child: Row(
                    children: [
                      Icon(Icons.library_music_outlined),
                      SizedBox(width: 12),
                      Text('Lieder verwalten'),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'members',
                  child: Row(
                    children: [
                      Icon(Icons.manage_accounts_outlined),
                      SizedBox(width: 12),
                      Text('Benutzer verwalten'),
                    ],
                  ),
                ),
              ],
              icon: const Icon(Icons.more_vert),
            ),
          IconButton(
            tooltip: 'Einstellungen',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _needsProfileSetup
          ? ProfileSetupScreen(
              uid: _user!.uid,
              email: _user!.email ?? '',
              initialName: _membership?.displayName ?? '',
              membershipRepository: widget.membershipRepository,
            )
          : Column(
              children: [
                if (_buildRoomInviteNotice() case final notice?) notice,
                if (_buildMembershipNotice() case final notice?) notice,
                Expanded(
                  child: StreamBuilder<List<SongieSong>>(
                    stream: _songsStream,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _CatalogErrorView(
                          error: snapshot.error,
                          onRetry: _retryCatalog,
                        );
                      }

                      if (!snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(),
                        );
                      }

                      final songs = snapshot.data!;
                      return LayoutBuilder(
                        builder: (context, constraints) {
                          final wideLayout = constraints.maxWidth >= 900;
                          if (!wideLayout) {
                            return SongLibraryPane(
                              songs: songs,
                              songRepository: widget.songRepository,
                              userId: _user?.uid,
                              onSelected: (song) =>
                                  _selectSong(song, wideLayout: false),
                            );
                          }

                          SongieSong? selectedSong;
                          for (final song in songs) {
                            if (song.id == _selectedSongId) {
                              selectedSong = song;
                              break;
                            }
                          }
                          selectedSong ??= songs.isEmpty ? null : songs.first;
                          final songForDisplay = selectedSong;

                          return Row(
                            children: [
                              SizedBox(
                                width: 340,
                                child: SongLibraryPane(
                                  songs: songs,
                                  songRepository: widget.songRepository,
                                  userId: _user?.uid,
                                  selectedSongId: songForDisplay?.id,
                                  onSelected: (song) =>
                                      _selectSong(song, wideLayout: true),
                                ),
                              ),
                              const VerticalDivider(width: 1, thickness: 1),
                              Expanded(
                                child: songForDisplay == null
                                    ? const Center(
                                        child: Text('Keine Lieder verfügbar'),
                                      )
                                    : Column(
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              28,
                                              12,
                                              20,
                                              12,
                                            ),
                                            child: Row(
                                              children: [
                                                const Spacer(),
                                                TextButton(
                                                  onPressed: () =>
                                                      _openPerformanceMode(
                                                        songForDisplay,
                                                      ),
                                                  child: const Text(
                                                    'Vollbild',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Divider(height: 1),
                                          Expanded(
                                            child: SongReaderContent(
                                              song: songForDisplay,
                                              settings: widget.settings,
                                              enableAutoScroll: true,
                                              songRepository: widget.songRepository,
                                              userId: _user?.uid,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

class _CatalogErrorView extends StatelessWidget {
  const _CatalogErrorView({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Der Liederkatalog konnte nicht geladen werden.',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Prüfe deine Internetverbindung und die Firestore-Sicherheitsregeln und versuche es erneut.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            if (error != null)
              SelectableText(
                error.toString(),
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
              ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onRetry,
              child: const Text('Erneut versuchen'),
            ),
          ],
        ),
      ),
    );
  }
}

enum _SongLibraryView { myCollection, allSongs, hidden }

class SongLibraryPane extends StatefulWidget {
  const SongLibraryPane({
    required this.songs,
    required this.songRepository,
    required this.onSelected,
    this.userId,
    this.selectedSongId,
    super.key,
  });

  final List<SongieSong> songs;
  final SongRepository songRepository;
  final String? userId;
  final String? selectedSongId;
  final ValueChanged<SongieSong> onSelected;

  @override
  State<SongLibraryPane> createState() => _SongLibraryPaneState();
}

class _SongLibraryPaneState extends State<SongLibraryPane> {
  final _searchController = TextEditingController();
  StreamSubscription<Map<String, SongPreference>>? _preferencesSubscription;
  Map<String, SongPreference> _preferences = {};
  String _query = '';
  _SongLibraryView _libraryView = _SongLibraryView.myCollection;
  int _ratingFilter = 0;
  bool _preferencesLoading = false;
  Object? _preferencesError;

  @override
  void initState() {
    super.initState();
    _subscribeToPreferences();
  }

  @override
  void didUpdateWidget(covariant SongLibraryPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      _libraryView = widget.userId == null
          ? _SongLibraryView.allSongs
          : _SongLibraryView.myCollection;
      _ratingFilter = 0;
      _subscribeToPreferences();
    }
  }

  void _subscribeToPreferences() {
    unawaited(_preferencesSubscription?.cancel());
    _preferences = {};
    _preferencesError = null;
    final uid = widget.userId;
    _preferencesLoading = uid != null;
    if (uid == null) return;

    _preferencesSubscription =
        widget.songRepository.watchMySongPreferences(uid: uid).listen(
      (preferences) {
        if (!mounted || widget.userId != uid) return;
        setState(() {
          _preferences = preferences;
          _preferencesLoading = false;
          _preferencesError = null;
        });
      },
      onError: (Object error) {
        if (!mounted || widget.userId != uid) return;
        setState(() {
          _preferencesLoading = false;
          _preferencesError = error;
        });
      },
    );
  }

  @override
  void dispose() {
    unawaited(_preferencesSubscription?.cancel());
    _searchController.dispose();
    super.dispose();
  }

  String _ratingFilterLabel(int value) => switch (value) {
        -1 => 'Noch nicht bewertet',
        1 => '1 Stern',
        2 => '2 Sterne',
        3 => '3 Sterne',
        4 => '4 Sterne',
        5 => '5 Sterne',
        _ => 'Alle Bewertungen',
      };

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final needsPreferences = widget.userId != null &&
        _libraryView != _SongLibraryView.allSongs;
    final canShowFilteredCollection = !needsPreferences ||
        (!_preferencesLoading && _preferencesError == null);
    final songs = widget.songs.where((song) {
      final preference = _preferences[song.id] ?? SongPreference.empty;
      final matchesView = switch (_libraryView) {
        _SongLibraryView.myCollection =>
          widget.userId == null || !preference.hidden,
        _SongLibraryView.allSongs => true,
        _SongLibraryView.hidden =>
          widget.userId != null && preference.hidden,
      };
      final matchesRating = _ratingFilter == 0 ||
          (_ratingFilter == -1
              ? preference.rating == null
              : preference.rating == _ratingFilter);
      final matchesQuery = query.isEmpty ||
          '${song.title} ${song.artist}'.toLowerCase().contains(query);
      return matchesView && matchesRating && matchesQuery;
    }).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Lieder suchen',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Suche löschen',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.clear),
                    ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        if (widget.userId != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<_SongLibraryView>(
                      value: _libraryView,
                      isExpanded: true,
                      isDense: true,
                      items: const [
                        DropdownMenuItem(
                          value: _SongLibraryView.myCollection,
                          child: Text('Meine Sammlung'),
                        ),
                        DropdownMenuItem(
                          value: _SongLibraryView.allSongs,
                          child: Text('Alle Lieder'),
                        ),
                        DropdownMenuItem(
                          value: _SongLibraryView.hidden,
                          child: Text('Ausgeblendet'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _libraryView = value);
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: _ratingFilter,
                      isExpanded: true,
                      isDense: true,
                      items: [
                        for (final value in [0, -1, 1, 2, 3, 4, 5])
                          DropdownMenuItem(
                            value: value,
                            child: Text(_ratingFilterLabel(value)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _ratingFilter = value);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_preferencesLoading)
          const LinearProgressIndicator(minHeight: 2),
        if (_preferencesError != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Text(
              'Deine persönlichen Song-Einstellungen konnten nicht geladen werden.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
            ),
          ),
        Expanded(
          child: !canShowFilteredCollection
              ? Center(
                  child: Text(
                    _preferencesError == null
                        ? 'Persönliche Sammlung wird geladen …'
                        : 'Persönliche Sammlung kann gerade nicht geladen werden.',
                    textAlign: TextAlign.center,
                  ),
                )
              : songs.isEmpty
                  ? Center(
                      child: Text(
                        widget.songs.isEmpty
                            ? 'Bisher wurden keine Lieder veröffentlicht.'
                            : 'Keine Lieder für diesen Filter gefunden.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.separated(
                      itemCount: songs.length,
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
                      separatorBuilder: (context, index) => const Divider(
                        height: 1,
                        indent: 12,
                        endIndent: 12,
                      ),
                      itemBuilder: (context, index) {
                        final song = songs[index];
                        final preference =
                            _preferences[song.id] ?? SongPreference.empty;
                        final selected = song.id == widget.selectedSongId;
                        final communityRating = song.ratingAverage
                            ?.toStringAsFixed(1)
                            .replaceFirst('.', ',');
                        return ListTile(
                          selected: selected,
                          selectedTileColor: const Color(0xFFF0F0F0),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                          title: Text(
                            song.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 2,
                            children: [
                              if (song.artist.isNotEmpty) Text(song.artist),
                              if (communityRating != null)
                                Text(
                                  '★ $communityRating (${song.ratingCount})',
                                ),
                              if (preference.rating != null)
                                Text('Meine: ${preference.rating}★'),
                            ],
                          ),
                          trailing: preference.hidden
                              ? const Icon(Icons.thumb_down, size: 18)
                              : null,
                          onTap: () => widget.onSelected(song),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
