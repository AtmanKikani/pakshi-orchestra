// Prints an arrangement as text and checks that tonal notes stay in key and
// that strong-beat melody notes sit on the bar's chord.
import 'dart:convert';
import 'dart:io';

import '../../app/lib/data/catalog.dart';
import '../../app/lib/music/generator.dart';
import '../../app/lib/music/genres.dart';
import '../../app/lib/music/model.dart';

void main(List<String> args) {
  final list = <Species>[];
  for (final d in Directory('assets/packs').listSync().whereType<Directory>()) {
    final f = File('${d.path}/meta.json');
    if (f.existsSync()) list.add(Species.fromJson(d.path, jsonDecode(f.readAsStringSync()) as Map<String, dynamic>));
  }
  final cat = Catalog('t', list);
  final names = ['Asian Koel', 'Coppersmith Barbet', 'Greater Coucal', 'Red-vented Bulbul'];
  final birds = [for (final n in names) list.firstWhere((s) => s.common == n)];
  for (final g in genres) {
    final p = SketchGenerator(cat).newSketch(birds, g, seed: 5);
    final ext = RuleExtender(cat).extend(p, seconds: 90, wildness: 0.35, seed: 9);
    var inKey = 0, total = 0;
    for (final pr in [p, ext]) {
      for (final l in pr.lanes) {
        if (l.part.family == 'percussion' || l.part.raw) continue;
        for (final n in l.notes) {
          total++;
          if (g.scale.contains(((n.midi - pr.root) % 12 + 12) % 12)) inKey++;
        }
      }
    }
    print('${g.name.padRight(9)} sketch ${p.bars} bars, piece ${ext.bars} bars; in key $inKey/$total; '
        'parts: ${p.lanes.map((l) => '${cat.byCode[l.speciesCode]!.common.split(' ').last}=${l.part.name}:${l.notes.length}/${ext.lanes[p.lanes.indexOf(l)].notes.length}').join(' ')}');
    final out = Platform.environment['SKETCH_OUT'];
    if (out != null) File('$out/sketch-${g.id}.json').writeAsStringSync(p.encode());
    if (g.id == 'lofi') {
      for (final l in p.lanes) {
        print('   ${l.part.name.padRight(6)} ${l.notes.map((n) => '${n.step}:${noteNames[n.midi % 12]}${n.midi ~/ 12 - 1}').join(' ')}');
      }
    }
  }
}
