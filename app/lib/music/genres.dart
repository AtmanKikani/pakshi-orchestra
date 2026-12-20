/// A genre preset sets tempo, scale, rhythm and effects. Birds stay the
/// instruments, and every value can be changed afterwards.
class Genre {
  final String id;
  final String name;
  final String hint;
  final int bpm;
  final int root;
  final List<int> scale; // semitones above the root
  final String scaleName;
  final double swing; // 0..0.5 of a 16th, applied to odd steps
  final String rhythm;
  final String effects;
  final double reverb; // wet 0..1
  final double room; // 0..1
  final double lowpassHz; // 0 = off
  final String kick, snare, hat; // 16-step patterns, x = hit, o = ghost
  final List<int> chords; // scale degrees, one per bar, looped
  final bool drone; // bass holds the tonic and fifth (raga)
  final double ratchet; // chance of stutter repeats (glitch)

  const Genre({
    required this.id,
    required this.name,
    required this.hint,
    required this.bpm,
    required this.root,
    required this.scale,
    required this.scaleName,
    required this.swing,
    required this.rhythm,
    required this.effects,
    required this.reverb,
    required this.room,
    this.lowpassHz = 0,
    required this.kick,
    required this.snare,
    required this.hat,
    required this.chords,
    this.drone = false,
    this.ratchet = 0,
  });
}

const minor = [0, 2, 3, 5, 7, 8, 10];
const dorian = [0, 2, 3, 5, 7, 9, 10];
const majorPenta = [0, 2, 4, 7, 9];
const lydian = [0, 2, 4, 6, 7, 9, 11];
const yaman = [0, 2, 4, 6, 7, 9, 11]; // Kalyan thaat: S R G M# P D N

const genres = <Genre>[
  Genre(
    id: 'lofi',
    name: 'Lo-fi',
    hint: 'Slow, swung beats, warm and dusty',
    bpm: 82,
    root: 2,
    scale: minor,
    scaleName: 'minor',
    swing: 0.18,
    rhythm: 'Swung, laid back',
    effects: 'Tape warmth, low-pass',
    reverb: 0.22,
    room: 0.55,
    lowpassHz: 7000,
    kick: 'x.....x...x.....',
    snare: '....x.......x...',
    hat: 'x.x.x.x.x.x.x.xo',
    chords: [0, 5, 2, 6],
  ),
  Genre(
    id: 'ambient',
    name: 'Ambient',
    hint: 'Long pads, lots of space and reverb',
    bpm: 68,
    root: 4,
    scale: lydian,
    scaleName: 'Lydian',
    swing: 0,
    rhythm: 'Free, sparse',
    effects: 'Large hall reverb',
    reverb: 0.55,
    room: 0.9,
    kick: 'x...............',
    snare: '................',
    hat: '........x.......',
    chords: [0, 1, 4, 0],
  ),
  Genre(
    id: 'raga',
    name: 'Raga',
    hint: 'A drone plus a raga scale and tala cycle',
    bpm: 76,
    root: 0,
    scale: yaman,
    scaleName: 'Yaman',
    swing: 0.05,
    rhythm: 'Teentaal, 16 beats',
    effects: 'Temple reverb',
    reverb: 0.35,
    room: 0.75,
    kick: 'x...x...x.......',
    snare: '........x...x...',
    hat: '..x...x...x...x.',
    chords: [0, 0, 4, 0],
    drone: true,
  ),
  Genre(
    id: 'house',
    name: 'House',
    hint: 'Four-on-the-floor, around 120 BPM',
    bpm: 120,
    root: 9,
    scale: minor,
    scaleName: 'minor',
    swing: 0.04,
    rhythm: 'Four on the floor',
    effects: 'Short room',
    reverb: 0.15,
    room: 0.4,
    kick: 'x...x...x...x...',
    snare: '....x.......x...',
    hat: '..x...x...x...x.',
    chords: [0, 5, 3, 4],
  ),
  Genre(
    id: 'jazz',
    name: 'Jazz',
    hint: 'Swing feel, richer chords',
    bpm: 108,
    root: 5,
    scale: dorian,
    scaleName: 'Dorian',
    swing: 0.33,
    rhythm: 'Swing',
    effects: 'Club room',
    reverb: 0.2,
    room: 0.5,
    kick: 'x.........x.....',
    snare: '....x.......x..o',
    hat: 'x..xx..xx..xx..x',
    chords: [1, 4, 0, 5],
  ),
  Genre(
    id: 'folk',
    name: 'Folk',
    hint: 'Simple, bright, pentatonic tunes',
    bpm: 100,
    root: 7,
    scale: majorPenta,
    scaleName: 'major pentatonic',
    swing: 0.08,
    rhythm: 'Lilting',
    effects: 'Open air',
    reverb: 0.2,
    room: 0.6,
    kick: 'x.......x.......',
    snare: '....x.......x...',
    hat: 'x...x...x...x...',
    chords: [0, 3, 4, 0],
  ),
  Genre(
    id: 'cinematic',
    name: 'Cinematic',
    hint: 'Slow build, big and wide',
    bpm: 64,
    root: 0,
    scale: minor,
    scaleName: 'minor',
    swing: 0,
    rhythm: 'Slow pulse',
    effects: 'Huge hall',
    reverb: 0.5,
    room: 0.95,
    kick: 'x.......x.......',
    snare: '............x...',
    hat: '................',
    chords: [0, 5, 2, 6],
  ),
  Genre(
    id: 'glitch',
    name: 'Glitch',
    hint: 'Chopped, stuttering calls',
    bpm: 128,
    root: 11,
    scale: minor,
    scaleName: 'minor',
    swing: 0,
    rhythm: 'Broken, stuttering',
    effects: 'Dry, tight',
    reverb: 0.08,
    room: 0.3,
    kick: 'x..x..x...x.x...',
    snare: '....x..x....x.x.',
    hat: 'xxx.x.xxx.xx.x.x',
    chords: [0, 0, 5, 6],
    ratchet: 0.25,
  ),
];

Genre genreById(String id) => genres.firstWhere((g) => g.id == id, orElse: () => genres.first);
