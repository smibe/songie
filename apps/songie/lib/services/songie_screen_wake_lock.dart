import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Keeps the display awake while at least one song reader is visible.
///
/// A reader is registered independently so opening performance mode on top of
/// a regular reader does not release the wake lock when either one is closed.
class SongieScreenWakeLock {
  SongieScreenWakeLock._();

  static final Set<Object> _activeReaders = <Object>{};
  static bool _preferenceEnabled = true;
  static bool _isHeld = false;
  static Future<void> _pendingOperation = Future<void>.value();

  static Future<void> attach(
    Object reader, {
    required bool enabled,
  }) async {
    _activeReaders.add(reader);
    _preferenceEnabled = enabled;
    await _synchronize();
  }

  static Future<void> updatePreference(bool enabled) async {
    _preferenceEnabled = enabled;
    await _synchronize();
  }

  static Future<void> detach(Object reader) async {
    _activeReaders.remove(reader);
    await _synchronize();
  }

  /// Reacquires the lock after a browser tab or app becomes visible again.
  static Future<void> refresh() => _synchronize(force: true);

  static Future<void> _synchronize({bool force = false}) {
    final operation = _pendingOperation.then((_) async {
      final shouldBeHeld = _activeReaders.isNotEmpty && _preferenceEnabled;
      if (!force && shouldBeHeld == _isHeld) return;

      try {
        if (shouldBeHeld) {
          await WakelockPlus.enable();
        } else {
          await WakelockPlus.disable();
        }
        _isHeld = shouldBeHeld;
      } catch (error) {
        // Unsupported browsers or OS-level restrictions must not prevent
        // users from reading a song.
        _isHeld = false;
        debugPrint('Could not update Songie screen wake lock: $error');
      }
    });
    _pendingOperation = operation;
    return operation;
  }
}
