import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../audio/engine.dart';
import '../../music/model.dart';
import '../../data/instruments.dart';
import '../../music/ai_arranger.dart';
import '../../music/ai_model.dart';
import '../theme.dart';
import '../widgets/bird_avatar.dart';
import '../widgets/sound_chooser.dart';
import 'pickers.dart';

Future<void> showExtendSheet(BuildContext context) =>
    showModalBottomSheet(context: context, isScrollControlled: true, builder: (_) => const _ExtendSheet());

class _ExtendSheet extends StatefulWidget {
  const _ExtendSheet();
  @override
  State<_ExtendSheet> createState() => _ExtendSheetState();
}

class _ExtendSheetState extends State<_ExtendSheet> {
  int seconds = 120;
  double wild = 0.35;
  List<Project>? versions;
  int? playingIdx;
  bool busy = false;
  bool useAi = true;
  bool aiReady = false;
  double? aiProgress;
  double? downloadProgress;
  String? aiError;

  Future<void> download() async {
    setState(() {
      downloadProgress = 0;
      aiError = null;
    });
    try {
      await downloadModel((v) {
        if (mounted) setState(() => downloadProgress = v);
      });
      final ok = AiModel.isPresent(await modelDir());
      if (mounted) setState(() => aiReady = ok);
    } catch (e) {
      if (mounted) setState(() => aiError = '$e');
    }
    if (mounted) setState(() => downloadProgress = null);
  }

  @override
  void initState() {
    super.initState();
    modelDir().then((d) {
      if (mounted && AiModel.isPresent(d)) setState(() => aiReady = true);
    });
    modelBundled().then((b) {
      if (b && mounted) setState(() => aiReady = true);
    });
  }

  @override
  void dispose() {
    AudioEngine.instance.stop();
    super.dispose();
  }

  Future<void> generate() async {
    if (useAi && aiReady) return generateAi();
    final app = AppState.i;
    final sketch = app.project!;
    final base = DateTime.now().millisecondsSinceEpoch % 100000;
    setState(
      () => versions = [
        for (var i = 0; i < 3; i++)
          app.extender.extend(sketch, seconds: seconds, wildness: wild, seed: base + i)
            ..title = '${sketch.title} · v${i + 1}',
      ],
    );
  }

  Future<void> generateAi() async {
    final app = AppState.i;
    final sketch = app.project!;
    setState(() {
      aiProgress = 0;
      aiError = null;
    });
    try {
      final model = await AiModel.load(await ensureModel()); // first use unpacks the bundled model
      final n = (versions?.length ?? 0) + 1;
      final p = await AiExtender(app.catalog, app.instruments, model).extend(
        sketch,
        seconds: seconds,
        wildness: wild,
        seed: DateTime.now().millisecondsSinceEpoch % 100000,
        onProgress: (v) {
          if (mounted) setState(() => aiProgress = v);
        },
      );
      p.title = '${sketch.title} · AI v$n';
      if (mounted) setState(() => versions = [...?versions, p]);
    } catch (e) {
      if (mounted) setState(() => aiError = '$e');
    }
    if (mounted) setState(() => aiProgress = null);
  }

  Future<void> preview(int i) async {
    final e = AudioEngine.instance;
    if (playingIdx == i) {
      await e.stop();
      setState(() => playingIdx = null);
      return;
    }
    setState(() => busy = true);
    final mix = await e.render(versions![i], AppState.i.catalog, AppState.i.instruments, loop: false);
    await e.playMix(mix, loop: false);
    setState(() {
      busy = false;
      playingIdx = i;
    });
  }

  Future<void> choose(int i) async {
    await AudioEngine.instance.stop();
    final app = AppState.i;
    app.project = versions![i];
    await app.save();
    app.goTab(2);
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHandle(),
          Text('Grow it into a full piece', style: Pk.display(24)),
          const SizedBox(height: 4),
          const Text(
            'Your sketch is the seed. Only your birds play; the extender writes what they play next.',
            style: TextStyle(fontSize: 13, color: Pk.muted, height: 1.4),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: aiReady ? () => setState(() => useAi = true) : null,
            child: _mode(
              'AI composer',
              aiReady ? 'On your phone' : 'Model not installed',
              aiReady
                  ? 'A music model continues your sketch: new melody and bass that grow from your birds\' phrases. Takes a little while.'
                  : 'The 237 MB model isn\'t on this phone yet.',
              useAi && aiReady,
              dim: !aiReady,
            ),
          ),
          if (!aiReady && modelUrl.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: downloadProgress != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Downloading the AI model… ${(downloadProgress! * 237).round()} of 237 MB',
                          style: const TextStyle(fontSize: 12, color: Pk.muted),
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(value: downloadProgress, color: Pk.accent, backgroundColor: Pk.avatar),
                      ],
                    )
                  : OutlinedButton.icon(
                      onPressed: download,
                      icon: const Icon(Icons.download, size: 18),
                      label: const Text('Download the AI model (237 MB, once)'),
                    ),
            ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => setState(() => useAi = false),
            child: _mode(
              'Arranger',
              'Instant',
              'Rules write each bird\'s part on a shared chord progression. Everything stays editable in the Studio.',
              !useAi || !aiReady,
            ),
          ),
          const SizedBox(height: 14),
          const Text('Length', style: TextStyle(fontSize: 13, color: Pk.muted)),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final s in const [30, 60, 120, 180])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: SizedBox(
                        width: double.infinity,
                        child: Text(s < 60 ? '$s s' : '${s ~/ 60} min', textAlign: TextAlign.center),
                      ),
                      selected: seconds == s,
                      showCheckmark: false,
                      backgroundColor: Pk.surfaceLo,
                      side: BorderSide(color: Pk.border),
                      selectedColor: Pk.accent,
                      labelStyle: TextStyle(color: seconds == s ? Pk.bg : Pk.text, fontWeight: FontWeight.w600),
                      onSelected: (_) => setState(() => seconds = s),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          const Text('Shape', style: TextStyle(fontSize: 13, color: Pk.muted)),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final (i, s) in const ['Intro', 'Verse', 'Chorus', 'Outro'].indexed)
                Expanded(
                  child: Container(
                    height: 34,
                    margin: const EdgeInsets.only(right: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: [
                        const Color(0xFF1F3A33),
                        const Color(0xFF2B5A50),
                        const Color(0xFF365E55),
                        const Color(0xFF1F3A33),
                      ][i],
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(s, style: const TextStyle(fontSize: 11)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Text('Wildness', style: TextStyle(fontSize: 13, color: Pk.muted)),
              const Spacer(),
              Text(
                wild < 0.3
                    ? 'Close to sketch'
                    : wild < 0.65
                    ? 'Balanced'
                    : 'Surprising',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          Slider(value: wild, onChanged: (v) => setState(() => wild = v)),
          const SizedBox(height: 6),
          const Text('Who plays what', style: TextStyle(fontSize: 13, color: Pk.muted)),
          const SizedBox(height: 6),
          ListenableBuilder(
            listenable: AppState.i,
            builder: (context, _) => Column(
              children: [
                for (final l in AppState.i.project!.lanes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        BirdAvatar(
                          species: AppState.i.catalog.byCode[l.speciesCode],
                          size: 28,
                          ring: Pk.role(l.part.family),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${AppState.i.catalog.byCode[l.speciesCode]!.common} · ${l.part.label}',
                            style: const TextStyle(fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        RoleChip(
                          label: soundLabel(l.sound, AppState.i.instruments),
                          color: l.isBird ? Pk.teal : Pk.accent,
                          dropdown: true,
                          onTap: () async {
                            await pickSound(context, AppState.i.catalog.byCode[l.speciesCode]!);
                            setState(() => versions = null); // regenerate with the new sounds
                          },
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (versions != null) ...[
            const SizedBox(height: 4),
            for (final (i, v) in versions!.indexed)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(color: const Color(0xFF14211C), borderRadius: BorderRadius.circular(12)),
                child: ListTile(
                  leading: IconButton(
                    icon: Icon(playingIdx == i ? Icons.stop_rounded : Icons.play_arrow_rounded),
                    onPressed: busy ? null : () => preview(i),
                  ),
                  title: Text('Version ${i + 1}'),
                  subtitle: Text(
                    '${v.bars} bars · ${(v.seconds / 60).floor()}:${(v.seconds % 60).round().toString().padLeft(2, '0')}',
                    style: const TextStyle(color: Pk.muted),
                  ),
                  trailing: TextButton(onPressed: () => choose(i), child: const Text('Use')),
                ),
              ),
          ],
          if (aiProgress != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: LinearProgressIndicator(value: aiProgress, color: Pk.accent, backgroundColor: Pk.avatar),
            ),
          if (aiError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('AI composer failed: $aiError', style: const TextStyle(color: Pk.record, fontSize: 12)),
            ),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: Pk.accent,
              foregroundColor: Pk.bg,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: aiProgress != null ? null : generate,
            child: Text(
              aiProgress != null
                  ? 'Composing… ${(aiProgress! * 100).round()}%'
                  : useAi && aiReady
                  ? (versions == null ? 'Compose with AI' : 'Compose another version')
                  : (versions == null ? 'Generate 3 versions' : 'Generate again'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _mode(String title, String tag, String body, bool enabled, {bool dim = false}) => Opacity(
    opacity: dim ? 0.45 : 1,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: enabled ? Pk.surfaceHi : const Color(0xFF14211C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: enabled ? Pk.accent : Pk.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            enabled ? Icons.radio_button_checked : Icons.radio_button_off,
            size: 18,
            color: enabled ? Pk.accent : Pk.muted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(width: 6),
                    Text(tag, style: const TextStyle(fontSize: 11, color: Pk.teal)),
                  ],
                ),
                const SizedBox(height: 2),
                Text(body, style: const TextStyle(fontSize: 12, color: Pk.muted)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
