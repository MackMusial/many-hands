// The signed-in app: five tabs along the bottom (port of components/Layout.jsx).
// IndexedStack keeps every tab alive, so switching tabs keeps your scroll
// position and search text instead of rebuilding the screen from scratch.
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/data_store.dart';
import '../widgets/common.dart';
import 'calendar_screen.dart';
import 'home_screen.dart';
import 'issues_screen.dart';
import 'me_screen.dart';
import 'members_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  void _goTo(int tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    // Wait for the first snapshot of members, issues and tasks.
    if (context.select<DataStore, bool>((d) => d.loading)) return const LoadingScreen();
    return Scaffold(
      body: IndexedStack(index: _tab, children: [
        HomeScreen(onSeeAllIssues: () => _goTo(1)),
        const IssuesScreen(),
        const CalendarScreen(),
        const MembersScreen(),
        const MeScreen(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _goTo,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt), label: 'Issues'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Calendar'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Members'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Me'),
        ],
      ),
    );
  }
}
