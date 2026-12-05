import 'package:flutter/material.dart';
import 'screens/home_screen.dart';
import 'screens/voices_screen.dart';
import 'screens/jobs_screen.dart';
import 'screens/settings_screen.dart';
import 'services/background_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initBackground();
  runApp(const DocVanBanApp());
}

class DocVanBanApp extends StatelessWidget {
  const DocVanBanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Doc Van Ban',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const MainShell(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _idx = 0;
  final _pages = const [
    HomeScreen(),
    VoicesScreen(),
    JobsScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_idx],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _idx,
        onDestinationSelected: (i) => setState(() => _idx = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home), label: 'Trang chu'),
          NavigationDestination(icon: Icon(Icons.record_voice_over), label: 'Giong doc'),
          NavigationDestination(icon: Icon(Icons.audiotrack), label: 'File am thanh'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Cai dat'),
        ],
      ),
    );
  }
}
