import 'dart:convert';

/// The part a bird plays. Each part belongs to one of the four role families
/// that the pack builder scores calls for.
enum Part {
  lead('Lead melody', 'melody', 'Clear call, tuned to the key'),
  arp('Arpeggio', 'melody', 'Short slices of the call, played in runs'),
  pad('Pad', 'melody', 'Call repeated softly into a held chord'),
  texture('Texture', 'texture', 'Raw call, untuned, drifting in the background'),
  bass('Bass', 'bass', 'Pitched far down, grainy and dark'),
  kick('Kick', 'percussion', 'Only the attack, tuned low'),
  snare('Snare / clap', 'percussion', 'Attack on the backbeat'),
  hat('Hi-hat', 'percussion', 'Short ticks on the off-beats');

  final String label;
  final String family;
  final String sound;
  const Part(this.label, this.family, this.sound);

  /// Plays the sample at its own pitch whatever the note says.
  bool get raw => this == Part.texture;

  /// Plays the whole call instead of gating it to the note length.
  bool get oneShot => this == Part.kick || this == Part.snare || this == Part.texture;
}

class Note {
  /// Position and length in 16th-note steps.
  int step;
  int len;
  int midi;
  double vel;
  Note(this.step, this.len, this.midi, [this.vel = 0.8]);

  Map<String, dynamic> toJson() => {'s': step, 'l': len, 'm': midi, 'v': vel};
  factory Note.fromJson(Map<String, dynamic> j) =>
      Note(j['s'] as int, j['l'] as int, j['m'] as int, (j['v'] as num).toDouble());
  Note copy() => Note(step, len, midi, vel);
}

class Lane {
  String speciesCode;
  int unit; // index into the species' call units
  Part part;
  double volume;
  double pan;
  bool muted;

  /// 'bird' plays the call itself; an instrument id (violin, piano...) plays
  /// that instrument in the call's intonation.
  String sound;
  List<Note> notes;
  Lane({
    required this.speciesCode,
    required this.unit,
    required this.part,
    this.volume = 0.8,
    this.pan = 0,
    this.muted = false,
    this.sound = 'bird',
    List<Note>? notes,
  }) : notes = notes ?? [];

  bool get isBird => sound == 'bird';

  Map<String, dynamic> toJson() => {
    'sp': speciesCode,
    'u': unit,
    'p': part.name,
    'vol': volume,
    'pan': pan,
    'mute': muted,
    'snd': sound,
    'n': notes.map((n) => n.toJson()).toList(),
  };
  factory Lane.fromJson(Map<String, dynamic> j) => Lane(
    speciesCode: j['sp'] as String,
    unit: j['u'] as int,
    part: Part.values.byName(j['p'] as String),
    volume: (j['vol'] as num).toDouble(),
    pan: (j['pan'] as num).toDouble(),
    muted: j['mute'] as bool? ?? false,
    sound: j['snd'] as String? ?? 'bird',
    notes: (j['n'] as List).map((e) => Note.fromJson(e as Map<String, dynamic>)).toList(),
  );
}

class Project {
  int? id;
  String title;
  String genre;
  int root; // pitch class 0..11
  int bpm;
  int bars;
  bool tuned;
  int seed;
  String status; // sketch | extended
  List<Lane> lanes;
  Project({
    this.id,
    required this.title,
    required this.genre,
    required this.root,
    required this.bpm,
    required this.bars,
    this.tuned = true,
    this.seed = 1,
    this.status = 'sketch',
    List<Lane>? lanes,
  }) : lanes = lanes ?? [];

  int get steps => bars * 16;
  double get seconds => bars * 4 * 60 / bpm;

  Map<String, dynamic> toJson() => {
    'title': title,
    'genre': genre,
    'root': root,
    'bpm': bpm,
    'bars': bars,
    'tuned': tuned,
    'seed': seed,
    'status': status,
    'lanes': lanes.map((l) => l.toJson()).toList(),
  };
  factory Project.fromJson(Map<String, dynamic> j, {int? id}) => Project(
    id: id,
    title: j['title'] as String,
    genre: j['genre'] as String,
    root: j['root'] as int,
    bpm: j['bpm'] as int,
    bars: j['bars'] as int,
    tuned: j['tuned'] as bool? ?? true,
    seed: j['seed'] as int? ?? 1,
    status: j['status'] as String? ?? 'sketch',
    lanes: (j['lanes'] as List).map((e) => Lane.fromJson(e as Map<String, dynamic>)).toList(),
  );
  String encode() => jsonEncode(toJson());
  Project copy() => Project.fromJson(toJson(), id: id);
}

const noteNames = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];
