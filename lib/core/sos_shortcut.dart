import 'package:flutter/foundation.dart';
import 'package:quick_actions/quick_actions.dart';

/// "Send SOS" in the menu that opens when the user long-presses the app icon.
///
/// Choosing it opens the app on the home screen, where the SOS countdown
/// starts (still cancellable). If the user has to sign in first, the request
/// waits and fires once they reach home, as long as it is recent.
abstract final class SosShortcut {
  static const type = 'action_sos';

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

  /// True once for a recent request; clears it either way.
  static bool take() {
    final at = requested.value;
    if (at == null) return false;
    requested.value = null;
    return DateTime.now().difference(at) < _fresh;
  }
}
