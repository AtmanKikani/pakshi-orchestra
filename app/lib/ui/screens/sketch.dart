import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../audio/engine.dart';
import '../../data/catalog.dart';
import '../../data/instruments.dart';
import '../../music/genres.dart';
import '../../music/model.dart';
import '../theme.dart';
import '../widgets/bird_avatar.dart';
import '../widgets/player_bar.dart';
import 'extend.dart';
import 'pickers.dart';

String describeCall(CallUnit u) {
  final khz = u.rootHz >= 1000 ? '${(u.rootHz / 1000).toStringAsFixed(1)} kHz' : '${u.rootHz.round()} Hz';
  if (u.durationMs < 180 && u.attackMs < 25) return 'Sharp, short call';
  if (u.pitched && u.rootHz < 900) return 'Low, deep hoot, $khz';
  if (u.pitched && u.durationMs > 150) return 'Clear whistle, $khz';
  if (u.flatness > 0.1) return 'Noisy chatter';
  return 'Bright call, $khz';
}

class SketchScreen extends StatefulWidget {
  const SketchScreen({super.key});
  @override
  State<SketchScreen> createState() => _SketchScreenState();
}

class _SketchScreenState extends State<SketchScreen> {
  final player = PlayerController(loop: true);
  int version = 0;

  void _changed() {
    version++;
    AppState.i.changed();
    player.refreshIfPlaying(version);
  }

  @override
  void dispose() {
    AudioEngine.instance.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.i;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) {
            final p = app.project!;
            final g = genreById(p.genre);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 20, 8),
                  child: Row(
                    children: [
                      _SquareButton(icon: Icons.chevron_left, onTap: () => Navigator.pop(context)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('SKETCH', style: TextStyle(fontSize: 12, letterSpacing: 1, color: Pk.muted)),
                            Text(p.title, style: Pk.display(24)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  child: Row(
                    children: [
                      _Segmented(
                        left: 'Tuned',
                        right: 'Raw',
                        leftOn: p.tuned,
                        onChanged: (v) {
                          p.tuned = v;
                          _changed();
                        },
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () async {
                            final picked = await showGenrePicker(context, p);
                            if (picked != null) {
                              app.setGenre(picked);
                              _changed();
                            }
                          },
                          child: Container(
                            height: 42,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Pk.accent),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  g.name,
                                  style: const TextStyle(color: Pk.accent, fontWeight: FontWeight.w600),
                                ),
                                Flexible(
                                  child: Text(
                                    ' · ${noteNames[p.root]} ${g.scaleName} · ${p.bpm}',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Pk.muted, fontSize: 13),
                                  ),
                                ),
                                const Spacer(),
                                const Icon(Icons.expand_more, size: 16),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Row(
                    children: [
                      Text('Suggested roles', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      Spacer(),
                      Text('Any bird can play any part', style: TextStyle(fontSize: 12, color: Pk.muted)),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: p.lanes.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) => _LaneRow(
                      lane: p.lanes[i],
                      onPart: () async {
                        final pick = await showRolePicker(context, p.lanes[i]);
                        if (pick != null) {
                          app.setPart(p.lanes[i], pick.$1, sound: pick.$2);
                          _changed();
                        }
                      },
                    ),
                  ),
                ),
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Pk.surface, borderRadius: BorderRadius.circular(14)),
                  child: Row(
                    children: [
                      PlayButton(player, version),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${p.seconds.toStringAsFixed(1)}-second loop · ${p.bars} bars',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            PlayProgress(seconds: p.seconds),
                            ListenableBuilder(
                              listenable: player,
                              builder: (_, _) => player.error == null
                                  ? const SizedBox.shrink()
                                  : Text(player.error!, style: const TextStyle(color: Pk.record, fontSize: 11)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _SquareButton(
                        icon: Icons.autorenew,
                        tooltip: 'New variation',
                        onTap: () {
                          app.reroll();
                          _changed();
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            foregroundColor: Pk.accent,
                            side: const BorderSide(color: Pk.accent),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () async {
                            await AudioEngine.instance.stop();
                            app.goTab(2);
                            if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
                          },
                          child: const Text(
                            'Edit in Studio',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            backgroundColor: Pk.accent,
                            foregroundColor: Pk.bg,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () async {
                            await AudioEngine.instance.stop();
                            if (context.mounted) await showExtendSheet(context);
                          },
                          child: const Text('Extend', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LaneRow extends StatelessWidget {
  final Lane lane;
  final VoidCallback onPart;
  const _LaneRow({required this.lane, required this.onPart});
  @override
  Widget build(BuildContext context) {
    final sp = AppState.i.catalog.byCode[lane.speciesCode]!;
    final color = Pk.role(lane.part.family);
    final firstBar = List<bool>.filled(16, false);
    for (final n in lane.notes) {
      if (n.step >= 0 && n.step < 16) firstBar[n.step] = true;
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(color: Pk.surface, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () =>
                    AudioEngine.instance.previewCall(sp.units[lane.unit], AppState.i.instruments.byId[lane.sound]),
                child: BirdAvatar(species: sp, size: 28, ring: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(sp.common, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              ),
              RoleChip(
                label: lane.isBird
                    ? lane.part.label
                    : '${lane.part.label} · ${soundLabel(lane.sound, AppState.i.instruments)}',
                color: color,
                dropdown: true,
                onTap: onPart,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              SizedBox(
                width: 118,
                child: Text(
                  describeCall(sp.units[lane.unit]),
                  style: const TextStyle(fontSize: 11, color: Pk.muted, height: 1.25),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    for (final on in firstBar)
                      Expanded(
                        child: Container(
                          height: 14,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: on ? color : Pk.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  final String left, right;
  final bool leftOn;
  final ValueChanged<bool> onChanged;
  const _Segmented({required this.left, required this.right, required this.leftOn, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    Widget seg(String t, bool on, bool v) => GestureDetector(
      onTap: () => onChanged(v),
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: on ? Pk.avatar : null, borderRadius: BorderRadius.circular(8)),
        child: Text(
          t,
          style: TextStyle(
            fontSize: 13,
            color: on ? Pk.text : Pk.muted,
            fontWeight: on ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: Pk.surface, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [seg(left, leftOn, true), seg(right, !leftOn, false)]),
    );
  }
}

class _SquareButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  const _SquareButton({required this.icon, required this.onTap, this.tooltip});
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip ?? '',
    child: Material(
      color: Pk.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 20)),
      ),
    ),
  );
}

class SquareButton extends _SquareButton {
  const SquareButton({required super.icon, required super.onTap, super.tooltip});
}
