import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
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
