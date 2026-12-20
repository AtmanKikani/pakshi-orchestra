import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../../audio/engine.dart';
import '../../data/catalog.dart';
import '../../data/xeno_canto.dart';
import '../theme.dart';
import '../widgets/bird_avatar.dart';
import 'bird.dart';
import 'walk.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String q = '';
  String filter = 'all'; // all | fav | percussion | bass | melody | texture
  List<XcRecording>? live;
  String? liveError;
  bool searching = false;

  Future<void> _searchLive() async {
    setState(() {
      searching = true;
      liveError = null;
    });
    try {
      final r = await XenoCanto.search(q);
      setState(() => live = r);
    } catch (e) {
      setState(() => liveError = '$e');
    }
    setState(() => searching = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppState.i;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        var list = app.catalog.search(q);
        if (filter == 'fav') list = list.where((s) => app.favourites.contains(s.code)).toList();
        if (roleFamilies.contains(filter)) {
          list = list.where((s) => (s.roleScores[filter] ?? 0) >= 0.5).toList()
            ..sort((a, b) => (b.roleScores[filter] ?? 0).compareTo(a.roleScores[filter] ?? 0));
        }
        return SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
                  child: Text('Library', style: Pk.display(30)),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: SearchField(
                    hint: 'Name, scientific name or family',
                    onChanged: (v) => setState(() {
                      q = v;
                      live = null;
                    }),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF15302A),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Pk.teal),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.place_outlined, size: 16, color: Pk.teal),
                      const SizedBox(width: 8),
                      Text(
                        '${app.catalog.region} district, India',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      Text(
                        '  ·  ${app.catalog.species.length} species offline',
                        style: const TextStyle(color: Pk.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 46,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    children: [
                      _chip('All', 'all'),
                      _chip('Favourites', 'fav'),
                      for (final r in roleFamilies) _chip('Good for: $r', r),
                    ],
                  ),
                ),
              ),
              SliverList.builder(itemCount: list.length, itemBuilder: (_, i) => _BirdRow(list[i])),
              if (q.trim().length >= 3)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                    child: OutlinedButton.icon(
                      onPressed: searching ? null : _searchLive,
                      icon: searching
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.travel_explore, size: 18),
                      label: Text('Search Xeno-canto for "${q.trim()}"'),
                    ),
                  ),
                ),
              if (liveError != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(liveError!, style: const TextStyle(color: Pk.record, fontSize: 12)),
                  ),
                ),
              if (live != null) ..._liveResults(live!),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        );
      },
    );
  }

  Widget _chip(String label, String id) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: ChoiceChip(
      label: Text(label),
      selected: filter == id,
      showCheckmark: false,
      backgroundColor: Pk.surfaceLo,
      side: BorderSide(color: Pk.border),
      selectedColor: Pk.accent,
      labelStyle: TextStyle(fontSize: 12, color: filter == id ? Pk.bg : Pk.text, fontWeight: FontWeight.w600),
      onSelected: (_) => setState(() => filter = id),
    ),
  );

  List<Widget> _liveResults(List<XcRecording> recs) {
    final bySpecies = <String, List<XcRecording>>{};
    for (final r in recs) {
      bySpecies.putIfAbsent(r.scientific, () => []).add(r);
    }
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
          child: Text(
            recs.isEmpty
                ? 'No remixable recordings in India for that search.'
                : 'From Xeno-canto (India, remixable licences only)',
            style: const TextStyle(fontSize: 12, color: Pk.muted),
          ),
        ),
      ),
      for (final e in bySpecies.entries) SliverToBoxAdapter(child: _LiveSpecies(e.key, e.value)),
    ];
  }
}

class _BirdRow extends StatelessWidget {
  final Species s;
  const _BirdRow(this.s);
  @override
  Widget build(BuildContext context) {
    final app = AppState.i;
    final fav = app.favourites.contains(s.code);
    final color = Pk.role(s.suggestedRole);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFF1D2C26))),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => AudioEngine.instance.previewUnit(s.units[s.bestUnitFor(s.suggestedRole)]),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                BirdAvatar(species: s, size: 48, ring: color),
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(color: Pk.accent, shape: BoxShape.circle),
                    child: const Icon(Icons.play_arrow_rounded, size: 14, color: Pk.bg),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BirdScreen(s))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.common, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  Text(
                    s.scientific,
                    style: const TextStyle(fontSize: 12, color: Pk.muted, fontStyle: FontStyle.italic),
                  ),
                  Text(
                    'Good for ${s.suggestedRole} · ${s.units.length} calls',
                    style: TextStyle(fontSize: 11, color: color),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Favourite',
            onPressed: () => app.toggleFavourite(s.code),
            icon: Icon(fav ? Icons.favorite : Icons.favorite_border, color: fav ? Pk.accent : Pk.muted),
          ),
        ],
      ),
    );
  }
}

class _LiveSpecies extends StatefulWidget {
  final String scientific;
  final List<XcRecording> recs;
  const _LiveSpecies(this.scientific, this.recs);
  @override
  State<_LiveSpecies> createState() => _LiveSpeciesState();
}

class _LiveSpeciesState extends State<_LiveSpecies> {
  InatPhoto? photo;
  @override
  void initState() {
    super.initState();
    InatPhoto.lookup(widget.scientific).then((p) {
      if (mounted) setState(() => photo = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.recs.first;
    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: BirdAvatar(networkUrl: photo?.url, size: 40, ring: Pk.teal),
      title: Text(first.english, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        '${widget.scientific} · ${widget.recs.length} recordings',
        style: const TextStyle(fontSize: 12, color: Pk.muted),
      ),
      children: [
        for (final r in widget.recs.take(8))
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            leading: IconButton(
              icon: const Icon(Icons.play_arrow_rounded),
              onPressed: () => AudioEngine.instance.previewUrl(r.fileUrl),
            ),
            title: Text('${r.type} · q${r.quality} · ${r.length}', style: const TextStyle(fontSize: 13)),
            subtitle: Text(
              '${r.recordist} · ${r.place}\n${r.lossless ? 'Lossless' : 'MP3'} ${r.sampleRate} Hz · XC${r.id}',
              style: const TextStyle(fontSize: 11, color: Pk.muted),
            ),
            isThreeLine: true,
          ),
        if (photo != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Photo ${photo!.credit}', style: const TextStyle(fontSize: 10, color: Pk.faint)),
          ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Text(
            'To play this bird as an instrument, add it to the pack list on the PC (tools/packbuilder).',
            style: TextStyle(fontSize: 11, color: Pk.muted),
          ),
        ),
      ],
    );
  }
}
