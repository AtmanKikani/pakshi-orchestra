// Prints the model prompt the app builds for a sketch, to compare with the reference tokenizer.
import 'dart:convert';
import 'dart:io';

import '../../app/lib/music/midi_tokens.dart';
import '../../app/lib/music/model.dart';

const gm = {'violin': 40, 'strings': 48, 'cello': 42, 'flute': 73, 'clarinet': 71, 'horn': 60, 'piano': 0, 'harp': 46,
  'marimba': 12, 'bird': 79};

void main(List<String> args) {
  final p = Project.fromJson(jsonDecode(File(args[0]).readAsStringSync()) as Map<String, dynamic>);
  final lanes = {for (var i = 0; i < p.lanes.length; i++) if (p.lanes[i].part != Part.texture) i};
  final programs = {for (final i in lanes) i: gm[p.lanes[i].sound] ?? 79};
  print(jsonEncode(encodeProject(p, lanes: lanes, programs: programs)));
}
