import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'audio/engine.dart';
import 'data/catalog_loader.dart';
import 'data/store.dart';
import 'ui/screens/library.dart';
import 'ui/screens/studio.dart';
import 'ui/screens/tracks.dart';
import 'ui/screens/walk.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await Store.open();
  final catalog = await loadCatalog();
  AppState.i = AppState(catalog, await store.favourites());
  await AudioEngine.instance.init();
  runApp(const PakshiApp());
}

class PakshiApp extends StatelessWidget {
  const PakshiApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Pakshi Orchestra',
        debugShowCheckedModeBanner: false,
        theme: Pk.theme(),
        home: const Shell(),
      );
}

class Shell extends StatelessWidget {
  const Shell({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppState.i;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => Scaffold(
        body: IndexedStack(index: app.tab, children: const [
          WalkScreen(),
          LibraryScreen(),
          StudioScreen(),
          TracksScreen(),
        ]),
        bottomNavigationBar: NavigationBar(
          backgroundColor: Pk.bg,
          indicatorColor: Pk.surfaceHi,
          height: 64,
          selectedIndex: app.tab,
          onDestinationSelected: (i) {
            if (i != app.tab) AudioEngine.instance.stop();
            app.goTab(i);
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.landscape_outlined), label: 'Walk'),
            NavigationDestination(icon: Icon(Icons.library_music_outlined), label: 'Library'),
            NavigationDestination(icon: Icon(Icons.tune), label: 'Studio'),
            NavigationDestination(icon: Icon(Icons.queue_music), label: 'Tracks'),
          ],
        ),
      ),
    );
  }
}
