import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../audio/engine.dart';
import '../../data/catalog.dart';
import '../../music/genres.dart';
import '../../music/model.dart';
import '../theme.dart';
import '../../data/instruments.dart';
import '../widgets/bird_avatar.dart';
import '../widgets/sound_chooser.dart';

/// Picks a bird's part and what plays it (the call itself, or an instrument).
Future<(Part, String)?> showRolePicker(BuildContext context, Lane lane) =>
    showModalBottomSheet<(Part, String)>(context: context, isScrollControlled: true, builder: (_) => _RolePicker(lane));

class _RolePicker extends StatefulWidget {
  final Lane lane;
  const _RolePicker(this.lane);
  @override
  State<_RolePicker> createState() => _RolePickerState();
}

class _RolePickerState extends State<_RolePicker> {
  late Part sel = widget.lane.part;
  late String sound = widget.lane.sound;

  void _preview(Species sp, Part part) =>
      AudioEngine.instance.previewCall(sp.units[sp.bestUnitFor(part.family)], AppState.i.instruments.byId[sound]);

  @override
  Widget build(BuildContext context) {
    final app = AppState.i;
    final sp = app.catalog.byCode[widget.lane.speciesCode]!;
    final betterFits =
        app.catalog.species
            .where((s) => s.code != sp.code && (s.roleScores[sel.family] ?? 0) > (sp.roleScores[sel.family] ?? 0))
            .toList()
          ..sort((a, b) {
            final pa = app.picked.contains(a.code) ? 1 : 0, pb = app.picked.contains(b.code) ? 1 : 0;
            if (pa != pb) return pb - pa;
            return (b.roleScores[sel.family] ?? 0).compareTo(a.roleScores[sel.family] ?? 0);
          });
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Handle(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BirdAvatar(species: sp, size: 48, ring: Pk.role(sel.family)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${sp.common} plays…', style: Pk.display(22)),
                      const SizedBox(height: 4),
                      const Text(
                        'Any bird can play anything. The fit tells you how close it will sound to what you expect.',
                        style: TextStyle(fontSize: 13, color: Pk.muted, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Played by', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            const Text(
              'An instrument plays the call\'s own glides and swells, like a violinist imitating the bird.',
              style: TextStyle(fontSize: 12, color: Pk.muted),
            ),
            const SizedBox(height: 8),
            SoundChooser(
              value: sound,
              onChanged: (v) {
                setState(() => sound = v);
                AppState.i.setPart(widget.lane, sel, sound: v); // saved straight away, no button needed
                _preview(sp, sel);
              },
            ),
            const SizedBox(height: 14),
            const Text('Part', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            for (final part in Part.values) _partRow(sp, part),
            const SizedBox(height: 10),
            if (betterFits.isNotEmpty)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  Text('Better fits for ${sel.label}:', style: const TextStyle(fontSize: 12, color: Pk.muted)),
                  for (final b in betterFits.take(2)) ...[
                    BirdAvatar(species: b, size: 22, ring: Pk.role(sel.family)),
                    Text(b.common, style: const TextStyle(fontSize: 12)),
                  ],
                ],
              ),
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: Pk.accent,
                foregroundColor: Pk.bg,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: () => Navigator.pop(context, (sel, sound)),
              child: Text(
                'Use as ${sel.label}${sound == 'bird' ? '' : ' · ${soundLabel(sound, AppState.i.instruments)}'}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _partRow(Species sp, Part part) {
    final on = part == sel;
    final fit = fitLabel(sp, part.family);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: on ? Pk.surfaceHi : const Color(0xFF14211C),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: on ? Pk.accent : Pk.border),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Preview',
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            onPressed: () => _preview(sp, part),
          ),
          Expanded(
            child: InkWell(
              onTap: () {
                setState(() => sel = part);
                AppState.i.setPart(widget.lane, part);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(part.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 8),
                        RoleChip(label: fit, color: Pk.fitColors[fit]!),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(part.sound, style: const TextStyle(fontSize: 11.5, color: Pk.muted)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<Genre?> showGenrePicker(BuildContext context, Project p) => showModalBottomSheet<Genre>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _GenrePicker(genreById(p.genre)),
);

class _GenrePicker extends StatefulWidget {
  final Genre current;
  const _GenrePicker(this.current);
  @override
  State<_GenrePicker> createState() => _GenrePickerState();
}

class _GenrePickerState extends State<_GenrePicker> {
  late Genre sel = widget.current;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Handle(),
          Text('Pick a vibe', style: Pk.display(24)),
          const SizedBox(height: 4),
          const Text(
            'A genre sets the tempo, scale, rhythm and effects. Your birds stay the instruments.',
            style: TextStyle(fontSize: 13, color: Pk.muted, height: 1.4),
          ),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 2.4,
            children: [
              for (final g in genres)
                InkWell(
                  onTap: () => setState(() => sel = g),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: g == sel ? Pk.surfaceHi : const Color(0xFF14211C),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: g == sel ? Pk.accent : Pk.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(
                          g.hint,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: Pk.muted),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text('${sel.name} sets', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _setting('Tempo', '${sel.bpm} BPM'),
              _setting('Scale', '${noteNames[sel.root]} ${sel.scaleName}'),
              _setting('Rhythm', sel.rhythm),
              _setting('Effects', sel.effects),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: Pk.accent,
              foregroundColor: Pk.bg,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: () => Navigator.pop(context, sel),
            child: const Text('Remake sketch', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          ),
        ],
      ),
    ),
  );

  Widget _setting(String k, String v) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: const Color(0xFF14211C), borderRadius: BorderRadius.circular(10)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k, style: const TextStyle(fontSize: 10, color: Pk.muted)),
        Text(v, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

class _Handle extends StatelessWidget {
  const _Handle();
  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 40,
      height: 4,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: Pk.borderHi, borderRadius: BorderRadius.circular(2)),
    ),
  );
}

class SheetHandle extends _Handle {
  const SheetHandle();
}
