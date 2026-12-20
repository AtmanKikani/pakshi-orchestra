import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_state.dart';
import '../../audio/engine.dart';
import '../../audio/renderer.dart';
import '../../audio/wav.dart';
import '../../data/instruments.dart';
import '../../music/generator.dart';
import '../../music/genres.dart';
import '../../music/midi.dart';
import '../../music/model.dart';
import '../theme.dart';
import '../widgets/bird_avatar.dart';
import '../widgets/player_bar.dart';
import '../widgets/sound_chooser.dart';
import 'pickers.dart';
import 'sketch.dart';

class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});
  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  final player = PlayerController(loop: false);
  int version = 0;
  int sel = 0;
  int bar = 0;
  int tabIdx = 0;
  bool exporting = false;

  void _changed() {
    version++;
    AppState.i.changed();
    player.refreshIfPlaying(version);
  }

  Future<void> _export(Project p) async {
    setState(() => exporting = true);
    try {
      final mix = await AudioEngine.instance.render(p, AppState.i.catalog, AppState.i.instruments, loop: false);
      final dir = await getApplicationDocumentsDirectory();
      final safe = p.title.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim().replaceAll(' ', '_');
      final f = File('${dir.path}/$safe.wav');
      await f.writeAsBytes(encodeWav24Stereo(mix, engineRate));
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(f.path, mimeType: 'audio/wav')],
          text: '${p.title}, made with Pakshi Orchestra.\n${_credits(p)}',
        ),
      );
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Future<void> _exportMidi(Project p) async {
    final dir = await getApplicationDocumentsDirectory();
    final safe = p.title.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim().replaceAll(' ', '_');
    final f = File('${dir.path}/$safe.mid');
    await f.writeAsBytes(projectToMidi(p, AppState.i.catalog, AppState.i.instruments));
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'audio/midi')],
        text: '${p.title}: one track per bird, pitch bend range 24 semitones.\n${_credits(p)}',
      ),
    );
  }

  String _credits(Project p) {
    final cat = AppState.i.catalog;
    final lines = <String>{};
    for (final l in p.lanes) {
      final sp = cat.byCode[l.speciesCode];
      if (sp == null) continue;
      final rec = sp.recordingFor(sp.units[l.unit]);
      if (rec != null) lines.add('${sp.common}: XC${rec.xc} by ${rec.recordist}, ${rec.licenseShort}');
    }
    return 'Bird recordings from xeno-canto.org:\n${lines.join('\n')}';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.i;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final p = app.project;
        if (p == null) {
          return const SafeArea(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Nothing open yet. Pick birds on the Walk tab, or open a saved track.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Pk.muted),
                ),
              ),
            ),
          );
        }
        sel = sel.clamp(0, max(0, p.lanes.length - 1));
        bar = bar.clamp(0, p.bars - 1);
        final g = genreById(p.genre);
        final mins = (p.seconds / 60).floor(), secs = (p.seconds % 60).round();
        return SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.title, style: Pk.display(20), maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text(
                            '${noteNames[p.root]} ${g.scaleName} · ${p.bpm} BPM · $mins:${secs.toString().padLeft(2, '0')}',
                            style: const TextStyle(fontSize: 12, color: Pk.muted),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Export',
                      enabled: !exporting,
                      icon: exporting
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.ios_share),
                      onSelected: (v) => v == 'midi' ? _exportMidi(p) : _export(p),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'wav', child: Text('Audio (24-bit WAV)')),
                        PopupMenuItem(value: 'midi', child: Text('MIDI with bird intonation')),
                      ],
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Pk.accent,
                        foregroundColor: Pk.bg,
                        minimumSize: const Size(64, 44),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        await app.save();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to Tracks')));
                        }
                      },
                      child: const Text('Save', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
                decoration: BoxDecoration(color: Pk.surface, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    PlayButton(player, version, size: 44),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Loop',
                      onPressed: () => setState(() => player.loop = !player.loop),
                      icon: Icon(Icons.repeat, color: player.loop ? Pk.teal : Pk.faint),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: PlayProgress(seconds: p.seconds)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 110,
                      child: Text('Birds', style: TextStyle(fontSize: 10, color: Pk.muted)),
                    ),
                    Expanded(
                      child: Row(
                        children: [
                          for (var b = 0; b < p.bars; b += max(1, p.bars ~/ 8))
                            Expanded(
                              child: Text('${b + 1}', style: const TextStyle(fontSize: 10, color: Pk.muted)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 5,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: p.lanes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, i) => _LaneStrip(
                    project: p,
                    lane: p.lanes[i],
                    selected: i == sel,
                    onTap: () => setState(() => sel = i),
                    onMute: () {
                      p.lanes[i].muted = !p.lanes[i].muted;
                      _changed();
                    },
                  ),
                ),
              ),
              if (p.lanes.isNotEmpty) _panel(p, p.lanes[sel]),
            ],
          ),
        );
      },
    );
  }

  Widget _panel(Project p, Lane lane) {
    final sp = AppState.i.catalog.byCode[lane.speciesCode]!;
    return Container(
      decoration: const BoxDecoration(
        color: Pk.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${sp.common} · ${lane.part.label}',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              for (final (i, t) in const ['Notes', 'Sound', 'Source call'].indexed)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: InkWell(
                    onTap: () => setState(() => tabIdx = i),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                      decoration: BoxDecoration(
                        color: tabIdx == i ? Pk.avatar : null,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(t, style: TextStyle(fontSize: 12, color: tabIdx == i ? Pk.text : Pk.muted)),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 200,
            child: switch (tabIdx) {
              0 => _notes(p, lane),
              1 => _sound(p, lane),
              _ => _source(lane),
            },
          ),
        ],
      ),
    );
  }

  Widget _notes(Project p, Lane lane) {
    final th = Theory(genreById(p.genre), p.root);
    final inBar = lane.notes.where((n) => n.step ~/ 16 == bar).toList();
    final all = lane.notes.map((n) => n.midi).toList()..sort();
    final mid = all.isEmpty ? 60 : all[all.length ~/ 2];
    final base = th.tonicNear(mid - 4);
    final rows = [for (var d = 7; d >= 0; d--) th.degree(d, base)];
    return Column(
      children: [
        Row(
          children: [
            IconButton(onPressed: bar > 0 ? () => setState(() => bar--) : null, icon: const Icon(Icons.chevron_left)),
            Text('Bar ${bar + 1} of ${p.bars}', style: const TextStyle(fontSize: 12)),
            IconButton(
              onPressed: bar < p.bars - 1 ? () => setState(() => bar++) : null,
              icon: const Icon(Icons.chevron_right),
            ),
            const Spacer(),
            Text(
              lane.part.raw || !p.tuned ? 'Raw: pitch ignored' : 'Tap to add or remove',
              style: const TextStyle(fontSize: 11, color: Pk.muted),
            ),
          ],
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              final cw = c.maxWidth / 16, rh = c.maxHeight / rows.length;
              return GestureDetector(
                onTapUp: (d) {
                  final s = (d.localPosition.dx / cw).floor().clamp(0, 15);
                  final r = (d.localPosition.dy / rh).floor().clamp(0, rows.length - 1);
                  final step = bar * 16 + s;
                  final hit = lane.notes.where(
                    (n) =>
                        n.step <= step && step < n.step + n.len && (rows.contains(n.midi) ? n.midi == rows[r] : true),
                  );
                  if (hit.isNotEmpty) {
                    lane.notes.remove(hit.first);
                  } else {
                    lane.notes.add(Note(step, lane.part.family == 'percussion' ? 1 : 2, rows[r], 0.8));
                  }
                  _changed();
                },
                child: CustomPaint(
                  size: Size(c.maxWidth, c.maxHeight),
                  painter: _RollPainter(inBar, rows, bar, Pk.role(lane.part.family)),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _sound(Project p, Lane lane) {
    final sp = AppState.i.catalog.byCode[lane.speciesCode]!;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const Text('Played by', style: TextStyle(fontSize: 12, color: Pk.muted)),
        const SizedBox(height: 6),
        SoundChooser(
          value: lane.sound,
          onChanged: (v) {
            lane.sound = v;
            AudioEngine.instance.previewCall(sp.units[lane.unit], AppState.i.instruments.byId[v]);
            _changed();
          },
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            const SizedBox(
              width: 70,
              child: Text('Volume', style: TextStyle(fontSize: 12, color: Pk.muted)),
            ),
            Expanded(
              child: Slider(
                value: lane.volume,
                onChanged: (v) => setState(() => lane.volume = v),
                onChangeEnd: (_) => _changed(),
              ),
            ),
          ],
        ),
        Row(
          children: [
            const SizedBox(
              width: 70,
              child: Text('Pan', style: TextStyle(fontSize: 12, color: Pk.muted)),
            ),
            Expanded(
              child: Slider(
                value: lane.pan,
                min: -1,
                max: 1,
                onChanged: (v) => setState(() => lane.pan = v),
                onChangeEnd: (_) => _changed(),
              ),
            ),
          ],
        ),
        Row(
          children: [
            const SizedBox(
              width: 70,
              child: Text('Part', style: TextStyle(fontSize: 12, color: Pk.muted)),
            ),
            RoleChip(
              label: lane.part.label,
              color: Pk.role(lane.part.family),
              dropdown: true,
              onTap: () async {
                final pick = await showRolePicker(context, lane);
                if (pick != null) {
                  lane.sound = pick.$2;
                  if (pick.$1 != lane.part) {
                    lane
                      ..part = pick.$1
                      ..unit = sp.bestUnitFor(pick.$1.family);
                    AppState.i.sketcher.fill(p);
                  }
                  _changed();
                }
              },
            ),
            const Spacer(),
            Text('Call ${lane.unit + 1} of ${sp.units.length}', style: const TextStyle(fontSize: 12, color: Pk.muted)),
            IconButton(
              tooltip: 'Next call',
              icon: const Icon(Icons.swap_horiz),
              onPressed: () {
                lane.unit = (lane.unit + 1) % sp.units.length;
                AudioEngine.instance.previewCall(sp.units[lane.unit], AppState.i.instruments.byId[lane.sound]);
                _changed();
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _source(Lane lane) {
    final sp = AppState.i.catalog.byCode[lane.speciesCode]!;
    final u = sp.units[lane.unit];
    final rec = sp.recordingFor(u);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => AudioEngine.instance.previewCall(u, AppState.i.instruments.byId[lane.sound]),
          child: BirdAvatar(species: sp, size: 56, ring: Pk.role(lane.part.family)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DefaultTextStyle(
            style: const TextStyle(fontSize: 12, color: Pk.muted, height: 1.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  describeCall(u),
                  style: const TextStyle(fontSize: 14, color: Pk.text, fontWeight: FontWeight.w600),
                ),
                Text('${u.durationMs} ms · root ${u.rootHz.round()} Hz · tap the photo to hear it'),
                if (rec != null) ...[
                  Text('XC${rec.xc} · ${rec.type} · quality ${rec.quality}'),
                  Text('${rec.recordist} · ${rec.place}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text('${rec.licenseShort} · original ${rec.format.toUpperCase()} ${rec.originalRate} Hz'),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LaneStrip extends StatelessWidget {
  final Project project;
  final Lane lane;
  final bool selected;
  final VoidCallback onTap, onMute;
  const _LaneStrip({
    required this.project,
    required this.lane,
    required this.selected,
    required this.onTap,
    required this.onMute,
  });

  @override
  Widget build(BuildContext context) {
    final sp = AppState.i.catalog.byCode[lane.speciesCode]!;
    final color = Pk.role(lane.part.family);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          color: selected ? Pk.surfaceHi : Pk.surfaceLo,
          borderRadius: BorderRadius.circular(8),
          border: selected ? Border.all(color: Pk.accent.withValues(alpha: 0.6)) : null,
        ),
        child: Row(
          children: [
            SizedBox(
              width: 110,
              child: Row(
                children: [
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: onMute,
                    child: Opacity(
                      opacity: lane.muted ? 0.35 : 1,
                      child: BirdAvatar(species: sp, size: 26, ring: color),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sp.common,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          lane.muted
                              ? 'Muted'
                              : (lane.isBird
                                    ? lane.part.label
                                    : '${lane.part.label} · ${soundLabel(lane.sound, AppState.i.instruments)}'),
                          style: TextStyle(fontSize: 10, color: color),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 6, 6, 6),
                child: SizedBox.expand(child: CustomPaint(painter: _ClipPainter(lane, project.steps, color, selected))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bars with notes drawn as clips; note ticks inside show the rhythm.
class _ClipPainter extends CustomPainter {
  final Lane lane;
  final int steps;
  final Color color;
  final bool selected;
  _ClipPainter(this.lane, this.steps, this.color, this.selected);

  @override
  void paint(Canvas canvas, Size size) {
    final bars = steps ~/ 16;
    final bw = size.width / bars;
    final used = List<bool>.filled(bars, false);
    for (final n in lane.notes) {
      if (n.step < steps) used[n.step ~/ 16] = true;
    }
    final fill = Paint()..color = selected ? const Color(0xFF2B5A50) : const Color(0xFF1F3A33);
    final edge = Paint()
      ..color = color.withValues(alpha: lane.muted ? 0.3 : 1)
      ..style = PaintingStyle.stroke;
    var b = 0;
    while (b < bars) {
      if (!used[b]) {
        b++;
        continue;
      }
      var e = b;
      while (e < bars && used[e]) {
        e++;
      }
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(b * bw, 0, (e - b) * bw - 1, size.height),
        const Radius.circular(5),
      );
      canvas.drawRRect(r, fill);
      canvas.drawRRect(r, edge);
      b = e;
    }
    final tick = Paint()..color = color.withValues(alpha: lane.muted ? 0.25 : 0.8);
    final sw = size.width / steps;
    for (final n in lane.notes) {
      canvas.drawRect(Rect.fromLTWH(n.step * sw, size.height * 0.3, max(1, sw * n.len * 0.8), size.height * 0.4), tick);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _RollPainter extends CustomPainter {
  final List<Note> notes;
  final List<int> rows;
  final int bar;
  final Color color;
  _RollPainter(this.notes, this.rows, this.bar, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rh = size.height / rows.length, cw = size.width / 16;
    for (var r = 0; r < rows.length; r++) {
      canvas.drawRect(
        Rect.fromLTWH(0, r * rh, size.width, rh),
        Paint()..color = r.isEven ? const Color(0xFF14211C) : const Color(0xFF1A2A24),
      );
    }
    final beat = Paint()..color = const Color(0xFF2A4038);
    for (var s = 0; s <= 16; s += 4) {
      canvas.drawRect(Rect.fromLTWH(s * cw, 0, 1, size.height), beat);
    }
    final p = Paint()..color = color;
    for (final n in notes) {
      var r = rows.indexOf(n.midi);
      if (r < 0) {
        // outside the shown octave: draw it on the nearest row, faded
        var best = 0;
        for (var i = 0; i < rows.length; i++) {
          if ((rows[i] - n.midi).abs() < (rows[best] - n.midi).abs()) best = i;
        }
        r = best;
      }
      final x = (n.step - bar * 16) * cw;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 1, r * rh + 2, max(4, n.len * cw - 2), rh - 4),
          const Radius.circular(3),
        ),
        p..color = color.withValues(alpha: rows.contains(n.midi) ? 0.5 + n.vel * 0.5 : 0.4),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
