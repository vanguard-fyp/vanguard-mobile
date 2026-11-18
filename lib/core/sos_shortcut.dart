import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:quick_actions/quick_actions.dart';

/// Ways to start an SOS without first finding the button in the app:
///
/// * "Send SOS" in the menu that opens on a long-press of the app icon.
/// * Android only: pressing power 3 times quickly (opt-in, see
///   [setPowerPress]) and the "Vanguard SOS" Quick Settings tile.
///
/// Each opens the app on the home screen, where the SOS countdown starts
/// (still cancellable). If the user has to sign in first, the request waits
/// and fires once they reach home, as long as it is recent.
abstract final class SosShortcut {
  static const type = 'action_sos';

  static const _native = MethodChannel('vanguard/sos_trigger');

  static bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Whether this phone offers the power-button SOS and the tile.
  static bool get hasPowerPress => _android;

  /// When the shortcut was last chosen and not yet handled.
  static final requested = ValueNotifier<DateTime?>(null);

  /// An older request is ignored, so a forgotten shortcut never fires later.
  static const _fresh = Duration(minutes: 5);

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Registers the shortcut. [onChosen] brings the home screen forward.
  static void init({required VoidCallback onChosen}) {
    if (!_supported) return;
    if (_android) _initNative(onChosen);
    const actions = QuickActions();
    actions
        .initialize((chosen) {
          if (chosen != type) return;
          requested.value = DateTime.now();
          onChosen();
        })
        .catchError((_) {});
    actions
        .setShortcutItems(const [
          ShortcutItem(type: type, localizedTitle: 'Send SOS'),
        ])
        .catchError((_) {});
  }

  static void _initNative(VoidCallback onChosen) {
    void request() {
      requested.value = DateTime.now();
      onChosen();
    }

    _native.setMethodCallHandler((call) async {
      if (call.method == 'sos') request();
    });
    // Opened by the power button or the tile while the app was closed.
    _native
        .invokeMethod<bool>('takeLaunch')
        .then((launched) {
          if (launched ?? false) request();
        })
        .catchError((_) {});
    // Bring the service back if Android stopped it (for example after the
    // app was force-stopped), as long as the user left it on.
    powerPressOn().then((on) {
      if (on) setPowerPress(true);
    });
  }

  /// Whether pressing power 3 times (about 1 a second) starts an SOS.
  static Future<bool> powerPressOn() async {
    if (!_android) return false;
    try {
      return await _native.invokeMethod<bool>('powerPressOn') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Turns the power-button SOS on or off. Returns whether it is now on.
  static Future<bool> setPowerPress(bool on) async {
    if (!_android) return false;
    try {
      return await _native.invokeMethod<bool>('setPowerPress', on) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Whether the SOS alert may open the app over the lock screen
  /// (notifications allowed, and full-screen alerts on Android 14+).
  static Future<bool> canOpenOverLock() async {
    if (!_android) return true;
    try {
      return await _native.invokeMethod<bool>('canOpenOverLock') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// Opens the Android setting that allows it.
  static Future<void> openOverLockSettings() async {
    if (!_android) return;
    try {
      await _native.invokeMethod<void>('openOverLockSettings');
    } catch (_) {}
  }

  /// Asks Android to add the "Vanguard SOS" tile to Quick Settings.
  /// Returns `added`, `declined`, or `manual` when the user must add it from
  /// the Quick Settings edit screen (Android 12 and older).
  static Future<String> addTile() async {
    if (!_android) return 'manual';
    try {
      return await _native.invokeMethod<String>('addTile') ?? 'manual';
    } catch (_) {
      return 'manual';
    }
  }

  /// True once for a recent request; clears it either way.
  static bool take() {
    final at = requested.value;
    if (at == null) return false;
    requested.value = null;
    return DateTime.now().difference(at) < _fresh;
  }
}
