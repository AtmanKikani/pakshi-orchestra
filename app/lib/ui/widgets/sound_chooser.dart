import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../audio/engine.dart';
import '../../data/catalog.dart';
import 'bird_avatar.dart';
import '../theme.dart';

/// "Played by": the bird's own call, or an instrument playing in its intonation.
class SoundChooser extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const SoundChooser({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final options = [('bird', 'Bird, as is'), for (final i in AppState.i.instruments.list) (i.id, i.label)];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (id, label) in options)
          ChoiceChip(
            label: Text(label),
            avatar: id == 'bird' ? Icon(Icons.flutter_dash, size: 16, color: value == id ? Pk.bg : Pk.teal) : null,
            selected: value == id,
            showCheckmark: false,
            backgroundColor: Pk.surfaceLo,
            side: const BorderSide(color: Pk.border),
            selectedColor: id == 'bird' ? Pk.teal : Pk.accent,
            labelStyle: TextStyle(fontSize: 12, color: value == id ? Pk.bg : Pk.text, fontWeight: FontWeight.w600),
            onSelected: (_) => onChanged(id),
          ),
      ],
    );
  }
}

/// Bottom sheet to choose what plays one bird, with a preview on every tap.
Future<void> pickSound(BuildContext context, Species s) => showModalBottomSheet(
  context: context,
  builder: (ctx) => StatefulBuilder(
    builder: (ctx, setState) {
      final app = AppState.i;
      final lane = app.project?.lanes.where((l) => l.speciesCode == s.code).firstOrNull;
      final value = lane?.sound ?? app.pickedSound[s.code] ?? 'bird';
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BirdAvatar(species: s, size: 40, ring: Pk.role(s.suggestedRole)),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${s.common} is played by', style: Pk.display(20))),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Bird as is, or an instrument singing the call\'s glides and swells. Tap to hear it.',
                style: TextStyle(fontSize: 12, color: Pk.muted),
              ),
              const SizedBox(height: 12),
              SoundChooser(
                value: value,
                onChanged: (v) {
                  app.setPickedSound(s.code, v);
                  setState(() {});
                  AudioEngine.instance.previewCall(s.units[s.bestUnitFor(s.suggestedRole)], app.instruments.byId[v]);
                },
              ),
            ],
          ),
        ),
      );
    },
  ),
);
