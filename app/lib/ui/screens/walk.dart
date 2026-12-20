import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../data/catalog.dart';
import '../theme.dart';
import '../../data/instruments.dart';
import '../widgets/bird_avatar.dart';
import '../widgets/sound_chooser.dart';
import 'sketch.dart';

class WalkScreen extends StatefulWidget {
  const WalkScreen({super.key});
  @override
  State<WalkScreen> createState() => _WalkScreenState();
}

class _WalkScreenState extends State<WalkScreen> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final app = AppState.i;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final list = app.catalog.search(q);
        final n = app.picked.length;
        return SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'BIRD WALK · ${app.catalog.region.toUpperCase()}',
                          style: const TextStyle(fontSize: 12, letterSpacing: 1, color: Pk.muted),
                        ),
                        const Spacer(),
                        const Icon(Icons.place_outlined, size: 14, color: Pk.teal),
                        const SizedBox(width: 4),
                        const Text('Offline ready', style: TextStyle(fontSize: 12, color: Pk.teal)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('Who did you hear?', style: Pk.display(30)),
                    const SizedBox(height: 4),
                    const Text(
                      'Pick 4 to 8 birds. Each one becomes an instrument.',
                      style: TextStyle(fontSize: 14, color: Pk.muted),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: _SearchField(hint: 'Search a bird you saw', onChanged: (v) => setState(() => q = v)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(
                            text: 'Spotted ',
                            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                          ),
                          TextSpan(
                            text: '$n of 8',
                            style: const TextStyle(color: Pk.muted, fontSize: 15),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    const Text('Most seen nearby first', style: TextStyle(fontSize: 12, color: Pk.muted)),
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? const _EmptyCatalog()
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          mainAxisExtent: 84,
                        ),
                        itemCount: list.length,
                        itemBuilder: (_, i) => _BirdTile(list[i]),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                child: SizedBox(
                  height: 54,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Pk.accent,
                      foregroundColor: Pk.bg,
                      disabledBackgroundColor: Pk.surface,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: n < 2
                        ? null
                        : () {
                            app.makeSketch();
                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SketchScreen()));
                          },
                    child: Text(
                      n < 2 ? 'Pick at least 2 birds' : 'Make a sketch with $n birds',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BirdTile extends StatelessWidget {
  final Species s;
  const _BirdTile(this.s);
  @override
  Widget build(BuildContext context) {
    final app = AppState.i;
    final on = app.picked.contains(s.code);
    final color = Pk.role(s.suggestedRole);
    return Material(
      color: on ? Pk.surfaceHi : Pk.surfaceLo,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: on ? Pk.accent : Pk.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => app.togglePick(s.code),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BirdAvatar(species: s, size: 32, ring: on ? color : Pk.faint),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.common,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.2),
                    ),
                  ),
                  if (on) const Icon(Icons.check, color: Pk.accent, size: 18),
                ],
              ),
              const Spacer(),
              Row(
                children: [
                  RoleChip(label: on ? cap(s.suggestedRole) : 'Tap to add', color: on ? color : Pk.faint),
                  if (on) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: RoleChip(
                        label: soundLabel(app.pickedSound[s.code] ?? 'bird', app.instruments),
                        color: (app.pickedSound[s.code] ?? 'bird') == 'bird' ? Pk.teal : Pk.accent,
                        dropdown: true,
                        onTap: () => pickSound(context, s),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  const _SearchField({required this.hint, required this.onChanged});
  @override
  Widget build(BuildContext context) => TextField(
    onChanged: onChanged,
    style: const TextStyle(fontSize: 14),
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Pk.muted),
      prefixIcon: const Icon(Icons.search, color: Pk.muted, size: 18),
      filled: true,
      fillColor: Pk.surface,
      contentPadding: EdgeInsets.zero,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
    ),
  );
}

class SearchField extends _SearchField {
  const SearchField({required super.hint, required super.onChanged});
}

class _EmptyCatalog extends StatelessWidget {
  const _EmptyCatalog();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(24),
    child: Text(
      'No birds match. Bird packs are built on the PC with tools/packbuilder.',
      textAlign: TextAlign.center,
      style: TextStyle(color: Pk.muted),
    ),
  );
}
