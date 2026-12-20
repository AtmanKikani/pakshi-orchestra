import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_state.dart';
import '../../audio/engine.dart';
import '../../data/catalog.dart';
import '../../music/midi.dart';
import '../theme.dart';
import '../widgets/sound_chooser.dart';
import '../widgets/bird_avatar.dart';
import 'sketch.dart';

class BirdScreen extends StatefulWidget {
  final Species s;
  const BirdScreen(this.s, {super.key});
  @override
  State<BirdScreen> createState() => _BirdScreenState();
}

class _BirdScreenState extends State<BirdScreen> {
  String hearAs = 'bird';
  Species get s => widget.s;

  @override
  Widget build(BuildContext context) {
    final app = AppState.i;
    final color = Pk.role(s.suggestedRole);
    return Scaffold(
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final picked = app.picked.contains(s.code);
          return CustomScrollView(
            slivers: [
              SliverAppBar(
                expandedHeight: 280,
                pinned: true,
                backgroundColor: Pk.bg,
                actions: [
                  IconButton(
                    onPressed: () => app.toggleFavourite(s.code),
                    icon: Icon(
                      app.favourites.contains(s.code) ? Icons.favorite : Icons.favorite_border,
                      color: Pk.accent,
                    ),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: s.photoAsset == null
                      ? Container(color: Pk.avatar)
                      : Image.asset(s.photoAsset!, fit: BoxFit.cover),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                sliver: SliverList.list(
                  children: [
                    PhotoCredit(s),
                    const SizedBox(height: 10),
                    Text(s.common, style: Pk.display(28)),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: s.scientific,
                            style: const TextStyle(fontStyle: FontStyle.italic),
                          ),
                          TextSpan(text: ' · ${s.family}'),
                        ],
                      ),
                      style: const TextStyle(color: Pk.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _stat('Status', s.status ?? 'Not listed'),
                        _stat('Good for', cap(s.suggestedRole), color: color),
                        _stat('Calls', '${s.units.length} cut from ${s.recordings.length}'),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Row(
                      children: [
                        Text('Calls', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                        Spacer(),
                        Text('Cleanest first, 48 kHz lossless', style: TextStyle(fontSize: 12, color: Pk.muted)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text('Hear each call as', style: TextStyle(fontSize: 12, color: Pk.muted)),
                    const SizedBox(height: 6),
                    SoundChooser(value: hearAs, onChanged: (v) => setState(() => hearAs = v)),
                    const SizedBox(height: 10),
                    for (final (i, u) in s.units.indexed) _unitRow(i, u),
                    const SizedBox(height: 16),
                    const Text('Recordings', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    for (final r in s.recordings)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'XC${r.xc} · ${r.type} · q${r.quality}\n${r.recordist} · ${r.place}, ${r.country}\n'
                          '${r.licenseShort} · original ${r.format.toUpperCase()} ${r.originalRate} Hz',
                          style: const TextStyle(fontSize: 12, color: Pk.muted, height: 1.45),
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        backgroundColor: picked ? Pk.surface : Pk.accent,
                        foregroundColor: picked ? Pk.text : Pk.bg,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: () => app.togglePick(s.code),
                      child: Text(
                        picked ? 'Remove from my walk' : 'Add to my walk',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _shareMidi(CallUnit u) async {
    final ins = AppState.i.instruments.byId[hearAs];
    final bytes = callToMidi(s, u, program: ins?.gmProgram ?? 40);
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${s.common.replaceAll(' ', '_')}_XC${u.xc}.mid');
    await f.writeAsBytes(bytes);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'audio/midi')],
        text: '${s.common} call as MIDI (pitch bend range 24)',
      ),
    );
  }

  Widget _stat(String k, String v, {Color? color}) => Expanded(
    child: Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Pk.surface, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(k, style: const TextStyle(fontSize: 11, color: Pk.muted)),
          const SizedBox(height: 2),
          Text(
            v,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    ),
  );

  Widget _unitRow(int i, CallUnit u) {
    final rec = s.recordingFor(u);
    final best = u.roles.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
      decoration: BoxDecoration(color: Pk.surface, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.play_arrow_rounded),
            onPressed: () => AudioEngine.instance.previewCall(u, AppState.i.instruments.byId[hearAs]),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(describeCall(u), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Text(
                  '${u.durationMs} ms · ${rec?.type ?? ''} · ${rec?.recordist ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Pk.muted),
                ),
              ],
            ),
          ),
          RoleChip(label: cap(best), color: Pk.role(best)),
          IconButton(
            tooltip: 'Share as MIDI',
            icon: const Icon(Icons.piano, size: 20, color: Pk.muted),
            onPressed: () => _shareMidi(u),
          ),
        ],
      ),
    );
  }
}
