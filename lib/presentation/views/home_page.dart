import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';

import '../widgets/navigation/bottom_nav_bar.dart';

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
    Icons.search_rounded,
    Icons.map_rounded,
    Icons.person_rounded,
  ];

  int _calculateSelectedIndex(BuildContext context) {
    try {
      final location = GoRouterState.of(context).uri.path;
      if (location.startsWith('/search')) return 1;
      if (location.startsWith('/map')) return 2;
      if (location.startsWith('/profile')) return 3;
    } catch (_) {}
    return 0;
  }

  void _onNavBarTap(int index) {
    context.go(_routes[index]);
  }

  @override
  Widget build(BuildContext context) {
    final currIndex = _calculateSelectedIndex(context);
    final isMap = currIndex == 2;
    // The SOS screen owns the whole display: no tab switching mid-emergency.
    final panic = context.select<HomeCubit, bool>((c) => c.state.panicMode);
    return Scaffold(
      extendBody: true,
      body: widget.child,
      bottomNavigationBar: isMap || panic
          ? null
          : BottomNavBar(
              currentIndex: currIndex,
              onTap: _onNavBarTap,
              iconList: iconList,
            ),
    );
  }
}
