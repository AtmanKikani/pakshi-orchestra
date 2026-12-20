/// Sampled instruments that can play a bird's call in its intonation.
/// Samples: VSCO 2 Community Edition (CC0), built by tools/packbuilder/build_instruments.py.
class Zone {
  final String asset;
  final double root; // measured pitch of the sample, MIDI
  Zone(this.asset, this.root);
}

class Instrument {
  final String id, label;
  final int lo, hi;
  final bool sustained;
  final bool unpitched; // drums: the call shapes them, but they keep their own pitch
  final List<Zone> zones;
  Instrument(this.id, this.label, this.lo, this.hi, this.sustained, this.zones, {this.unpitched = false});

  factory Instrument.fromJson(String base, Map<String, dynamic> j) => Instrument(
    j['id'] as String,
    j['label'] as String,
    (j['range'] as List)[0] as int,
    (j['range'] as List)[1] as int,
    j['sustained'] as bool,
    [for (final z in j['zones'] as List) Zone('$base/${j['id']}/${(z as Map)['file']}', (z['root'] as num).toDouble())],
  );

  /// General MIDI program, for MIDI export.
  int get gmProgram =>
      const {
        'violin': 40,
        'strings': 48,
        'cello': 42,
        'flute': 73,
        'clarinet': 71,
        'horn': 60,
        'piano': 0,
        'harp': 46,
        'marimba': 12,
      }[id] ??
      0;
}

class InstrumentSet {
  final List<Instrument> list;
  final Map<String, Instrument> byId;
  InstrumentSet(this.list) : byId = {for (final i in list) i.id: i};
  static final empty = InstrumentSet([]);
}

String soundLabel(String sound, InstrumentSet set) => sound == 'bird' ? 'Bird' : set.byId[sound]?.label ?? sound;
