import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../audio/engine.dart';
import '../theme.dart';

/// Renders the open project and plays it; re-renders when [version] changes
/// while playing so edits are heard straight away.
class PlayerController extends ChangeNotifier {
  bool rendering = false;
  bool loop;
  String? error;
  int _rendered = -1;
  PlayerController({this.loop = true});

  bool get playing => AudioEngine.instance.playing.value;

  Future<void> toggle(int version) async {
    if (playing) {
      await AudioEngine.instance.stop();
      notifyListeners();
      return;
    }
    await play(version);
  }

  Future<void> play(int version) async {
    final p = AppState.i.project;
    if (p == null) return;
    rendering = true;
    error = null;
    notifyListeners();
    try {
      final mix = await AudioEngine.instance.render(p, AppState.i.catalog, loop: loop);
      _rendered = version;
      await AudioEngine.instance.playMix(mix, loop: loop);
    } catch (e) {
      error = '$e';
    }
    rendering = false;
    notifyListeners();
  }

  Future<void> refreshIfPlaying(int version) async {
    if (playing && version != _rendered && !rendering) await play(version);
  }
}

class PlayButton extends StatelessWidget {
  final PlayerController c;
  final int version;
  final double size;
  const PlayButton(this.c, this.version, {super.key, this.size = 48});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([c, AudioEngine.instance.playing]),
        builder: (_, _) => SizedBox(
          width: size,
          height: size,
          child: IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: Pk.accent, foregroundColor: Pk.bg),
            onPressed: c.rendering ? null : () => c.toggle(version),
            icon: c.rendering
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Pk.bg))
                : Icon(c.playing ? Icons.stop_rounded : Icons.play_arrow_rounded),
          ),
        ),
      );
}

/// Thin progress line driven by the engine's play position.
class PlayProgress extends StatefulWidget {
  final double seconds;
  const PlayProgress({super.key, required this.seconds});
  @override
  State<PlayProgress> createState() => _PlayProgressState();
}

class _PlayProgressState extends State<PlayProgress> {
  Timer? t;
  double v = 0;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(milliseconds: 50), (_) {
      final e = AudioEngine.instance;
      final pos = e.playing.value ? e.position().inMicroseconds / 1e6 : 0.0;
      final len = e.lastSeconds > 0 ? e.lastSeconds : widget.seconds;
      if (mounted) setState(() => v = len == 0 ? 0 : (pos % len) / len);
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: LinearProgressIndicator(value: v, minHeight: 4, backgroundColor: Pk.avatar, color: Pk.accent),
      );
}
