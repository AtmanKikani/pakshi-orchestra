import 'package:flutter/foundation.dart';

import 'audio/engine.dart';
import 'data/catalog.dart';
import 'data/instruments.dart';
import 'data/store.dart';
import 'music/arranger.dart';
import 'music/generator.dart';
import 'music/genres.dart';
import 'music/model.dart';

/// App-wide state: the catalogue, the birds picked on a walk, favourites
/// and the project open in Sketch or Studio.
class AppState extends ChangeNotifier {
  AppState(this.catalog, this.favourites, this.instruments)
    : sketcher = SketchGenerator(catalog),
      extender = RuleExtender(catalog);

  final Catalog catalog;
  final InstrumentSet instruments;
  final Set<String> favourites;
  final SketchGenerator sketcher;
  final NoteExtender extender;
  final picked = <String>[]; // species codes, in the order tapped
  final pickedSound = <String, String>{}; // species code -> 'bird' or an instrument id
  Project? project;
  int tab = 0;

  static late AppState i;

  void togglePick(String code) {
    picked.contains(code) ? picked.remove(code) : picked.add(code);
    notifyListeners();
  }

  Future<void> toggleFavourite(String code) async {
    final on = !favourites.contains(code);
    on ? favourites.add(code) : favourites.remove(code);
    notifyListeners();
    await Store.instance.setFavourite(code, on);
  }

  void goTab(int t) {
    tab = t;
    notifyListeners();
  }

  Project makeSketch({Genre? genre}) {
    final birds = picked.map((c) => catalog.byCode[c]).whereType<Species>().toList();
    final n = (Store.instance.hashCode + DateTime.now().millisecond) % 1000 + 1;
    project = sketcher.newSketch(birds, genre ?? genres.first, title: 'Morning chorus', seed: n);
    for (final l in project!.lanes) {
      l.sound = pickedSound[l.speciesCode] ?? 'bird';
    }
    notifyListeners();
    return project!;
  }

  void setGenre(Genre g) {
    final p = project!;
    p
      ..genre = g.id
      ..bpm = g.bpm
      ..root = g.root
      ..bars = sketchForm(g.bpm).first.bars;
    sketcher.fill(p);
    notifyListeners();
  }

  void reroll() {
    project!.seed++;
    sketcher.fill(project!);
    notifyListeners();
  }

  void setPart(Lane lane, Part part, {String? sound}) {
    final sp = catalog.byCode[lane.speciesCode]!;
    if (sound != null) lane.sound = sound;
    if (lane.part == part) {
      notifyListeners();
      return; // only the sound changed: keep the notes
    }
    lane
      ..part = part
      ..unit = sp.bestUnitFor(part.family);
    final p = project!;
    if (p.status == 'extended') {
      Arranger(catalog).arrange(p, pieceForm(p.bars)); // keep the piece's length and form
    } else {
      sketcher.fill(p);
    }
    notifyListeners();
  }

  void setPickedSound(String code, String sound) {
    pickedSound[code] = sound;
    for (final l in project?.lanes ?? const <Lane>[]) {
      if (l.speciesCode == code) l.sound = sound;
    }
    notifyListeners();
  }

  void changed() => notifyListeners();

  Future<void> save() async {
    if (project == null) return;
    await Store.instance.saveTrack(project!);
    notifyListeners();
  }

  Future<void> open(int id) async {
    await AudioEngine.instance.stop();
    project = await Store.instance.loadTrack(id);
    tab = 2;
    notifyListeners();
  }
}
