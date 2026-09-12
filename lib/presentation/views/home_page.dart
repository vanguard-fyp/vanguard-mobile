import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/navigation/bottom_nav_bar.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.child});
  final Widget child;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _currIndex = 0;

  final List<String> _routes = ['/home', '/search', '/map', '/profile'];

  final iconList = <IconData>[
    Icons.home,
    Icons.search,
    Icons.map,
    Icons.person,
  ];

  void _onNavBarTap(int index) {
    setState(() {
      _currIndex = index;
    });
    context.go(_routes[index]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: widget.child,
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.go('/matching'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
        child: Icon(Icons.sos),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomNavBar(
        currentIndex: _currIndex,
        onTap: _onNavBarTap,
        iconList: iconList,
      ),
    );
  }
}
