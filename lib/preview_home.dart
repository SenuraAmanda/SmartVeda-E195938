import 'package:flutter/material.dart';
import 'dashboard.dart';
import 'ui.dart';
import 'profile.dart';
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.initialName = 'Senura', this.email = '', this.onSignOut});
  final String initialName, email;
  final VoidCallback? onSignOut;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int selectedIndex = 0;
  int goal = 10000;
  late String name;
  @override
  void initState() { super.initState(); name = widget.initialName; }
  void changePage(int index) => setState(() => selectedIndex = index);

  Widget getPage() {
    if (selectedIndex == 0) return Dashboard(userName: name, onOpenTab: changePage);
    if (selectedIndex == 4) return ProfilePage(userName: name, email: widget.email,
        stepGoal: goal, onActivity: () => changePage(2), onSignOut: widget.onSignOut,
        onSave: (newName, newGoal) => setState(() { name = newName; goal = newGoal; selectedIndex = 0; }));
    const titles = ['Home', 'Medicine', 'Activity', 'Personal health', 'Profile'];
    return Center(child: Padding(padding: const EdgeInsets.all(20),
        child: EmptyPanel(Icons.construction, '${titles[selectedIndex]} — coming in a later commit')));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(bottom: false, child: getPage()),
    bottomNavigationBar: NavigationBar(selectedIndex: selectedIndex,
        onDestinationSelected: changePage, destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.medication_outlined), label: 'Medicine'),
          NavigationDestination(icon: Icon(Icons.directions_walk), label: 'Activity'),
          NavigationDestination(icon: Icon(Icons.favorite_outline), label: 'Health'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profile'),
        ]),
  );
}

