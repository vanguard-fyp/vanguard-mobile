import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';

import '../widgets/navigation/bottom_nav_bar.dart';

/// Lets a tab page handle the system back gesture before the shell does
/// (e.g. the map closing turn-by-turn navigation or a search first).
/// A handler returns true when it consumed the back press.
class TabBackInterceptor {
  TabBackInterceptor._();

  static final List<bool Function()> _handlers = [];

  static void add(bool Function() handler) => _handlers.add(handler);

  static void remove(bool Function() handler) => _handlers.remove(handler);

  static bool _dispatch() {
    for (final handler in _handlers.reversed.toList()) {
      if (handler()) return true;
    }
    return false;
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.child});
  final Widget child;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final List<String> _routes = ['/home', '/search', '/map', '/profile'];

  final iconList = <IconData>[
    Icons.home_rounded,
    Icons.warning_rounded,
    Icons.map_rounded,
    Icons.person_rounded,
  ];

  /// Tabs visited before the current one, so system back returns to the
  /// previous screen instead of closing the app.
  final List<int> _tabHistory = [];
  int? _lastIndex;

  int _calculateSelectedIndex(BuildContext context) {
    try {
      final location = GoRouterState.of(context).uri.path;
      if (location.startsWith('/search')) return 1;
      if (location.startsWith('/map')) return 2;
      if (location.startsWith('/profile')) return 3;
    } catch (_) {}
    return 0;
  }

  void _trackTab(int index) {
    final last = _lastIndex;
    if (last != null && last != index) {
      _tabHistory
        ..remove(last)
        ..add(last);
      _tabHistory.remove(index);
    }
    _lastIndex = index;
  }

  void _onNavBarTap(int index) {
    context.go(_routes[index]);
  }

  void _onBack(int currIndex) {
    if (TabBackInterceptor._dispatch()) return;
    if (_tabHistory.isNotEmpty) {
      final previous = _tabHistory.removeLast();
      _lastIndex = null; // don't push the tab we're leaving back on
      context.go(_routes[previous]);
      return;
    }
    if (currIndex != 0) {
      _lastIndex = null;
      context.go(_routes[0]);
      return;
    }
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final currIndex = _calculateSelectedIndex(context);
    _trackTab(currIndex);
    final isMap = currIndex == 2;
    final panic = context.select<HomeCubit, bool>((c) => c.state.panicMode);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack(currIndex);
      },
      child: Scaffold(
        extendBody: true,
        body: widget.child,
        bottomNavigationBar: isMap || panic
            ? null
            : BottomNavBar(
                currentIndex: currIndex,
                onTap: _onNavBarTap,
                iconList: iconList,
              ),
      ),
    );
  }
}
