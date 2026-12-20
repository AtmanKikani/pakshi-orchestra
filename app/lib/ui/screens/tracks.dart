import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../data/store.dart';
import '../theme.dart';

class TracksScreen extends StatefulWidget {
  const TracksScreen({super.key});
  @override
  State<TracksScreen> createState() => _TracksScreenState();
}

class _TracksScreenState extends State<TracksScreen> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: AppState.i,
    builder: (context, _) => FutureBuilder<List<TrackRow>>(
      future: Store.instance.tracks(),
      builder: (context, snap) {
        final rows = snap.data ?? [];
        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            children: [
              Text('My music', style: Pk.display(30)),
              const SizedBox(height: 14),
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('Saved sketches and pieces show up here.', style: TextStyle(color: Pk.muted)),
                ),
              for (final t in rows)
                Dismissible(
                  key: ValueKey(t.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(Icons.delete_outline, color: Pk.record),
                  ),
                  onDismissed: (_) async {
                    await Store.instance.deleteTrack(t.id);
                    AppState.i.changed();
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(color: Pk.surface, borderRadius: BorderRadius.circular(14)),
                    child: ListTile(
                      onTap: () => AppState.i.open(t.id),
                      leading: const Icon(Icons.graphic_eq, color: Pk.teal),
                      title: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${t.birds} birds · ${(t.seconds / 60).floor()}:${(t.seconds % 60).round().toString().padLeft(2, '0')} · ${_ago(t.updated)}',
                        style: const TextStyle(fontSize: 12, color: Pk.muted),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: t.status == 'extended' ? Pk.teal : Pk.accent,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          cap(t.status),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Pk.bg),
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Pk.border),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Bring your own MIDI', style: TextStyle(fontWeight: FontWeight.w600)),
                    SizedBox(height: 4),
                    Text(
                      'Importing a .mid file and recording from a keyboard come in the next build.',
                      style: TextStyle(fontSize: 12, color: Pk.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Export from the Studio: 24-bit WAV with recordist credits.',
                style: TextStyle(fontSize: 12, color: Pk.muted),
              ),
            ],
          ),
        );
      },
    ),
  );

  String _ago(DateTime d) {
    final m = DateTime.now().difference(d).inMinutes;
    if (m < 60) return '${m}m ago';
    if (m < 1440) return '${m ~/ 60}h ago';
    return '${m ~/ 1440}d ago';
  }
}
