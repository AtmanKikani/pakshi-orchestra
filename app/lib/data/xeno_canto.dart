import 'dart:convert';

import 'package:http/http.dart' as http;

/// Keys are passed at build time from the git-ignored .env
/// (flutter build apk --dart-define-from-file=.env).
const xcKey = String.fromEnvironment('XC_API_KEY');
const _ua = {'User-Agent': 'PakshiOrchestra/0.1 (personal prototype)'};

class XcRecording {
  final String id,
      english,
      genus,
      species,
      type,
      quality,
      recordist,
      license,
      country,
      place,
      fileUrl,
      fileName,
      length;
  final int sampleRate;
  XcRecording.fromJson(Map<String, dynamic> j)
    : id = '${j['id']}',
      english = j['en'] as String? ?? '',
      genus = j['gen'] as String? ?? '',
      species = j['sp'] as String? ?? '',
      type = j['type'] as String? ?? '',
      quality = j['q'] as String? ?? '',
      recordist = j['rec'] as String? ?? '',
      license = j['lic'] as String? ?? '',
      country = j['cnt'] as String? ?? '',
      place = j['loc'] as String? ?? '',
      fileUrl = j['file'] as String? ?? '',
      fileName = j['file-name'] as String? ?? '',
      length = j['length'] as String? ?? '',
      sampleRate = int.tryParse('${j['smp']}') ?? 0;

  String get scientific => '$genus $species';
  bool get remixable {
    final l = license.toLowerCase();
    return l.contains('creativecommons') && !l.contains('-nd') && !l.contains('/nd');
  }

  bool get lossless => fileName.toLowerCase().endsWith('.wav') || fileName.toLowerCase().endsWith('.flac');
}

class XenoCanto {
  /// Free-text search: matches English names, or "genus species".
  static Future<List<XcRecording>> search(String text, {String? country = 'India'}) async {
    if (xcKey.isEmpty) throw StateError('No Xeno-canto key in this build');
    final words = text.trim();
    final parts = words.split(RegExp(r'\s+'));
    // "Eudynamys scolopaceus": capitalised genus, lower-case species epithet.
    final looksScientific =
        parts.length == 2 && RegExp(r'^[A-Z][a-z]+$').hasMatch(parts[0]) && RegExp(r'^[a-z]+$').hasMatch(parts[1]);
    final q = StringBuffer(looksScientific ? 'gen:${parts[0]} sp:${parts[1]}' : 'en:"$words"');
    q.write(' grp:birds q:">C"');
    if (country != null) q.write(' cnt:"$country"');
    final uri = Uri.https('xeno-canto.org', '/api/3/recordings', {
      'query': q.toString(),
      'key': xcKey,
      'per_page': '100',
    });
    final r = await http.get(uri, headers: _ua);
    if (r.statusCode != 200) throw StateError('Xeno-canto: ${r.statusCode}');
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    final recs = (j['recordings'] as List? ?? [])
        .map((e) => XcRecording.fromJson(e as Map<String, dynamic>))
        .where((e) => e.remixable)
        .toList();
    recs.sort((a, b) {
      final qa = a.quality.compareTo(b.quality);
      if (qa != 0) return qa;
      return (b.lossless ? 1 : 0) - (a.lossless ? 1 : 0);
    });
    return recs;
  }
}

/// Photo for a species from iNaturalist (no key), with its credit line.
class InatPhoto {
  final String url, credit, license;
  InatPhoto(this.url, this.credit, this.license);
  static final _cache = <String, InatPhoto?>{};

  static Future<InatPhoto?> lookup(String scientific) async {
    if (_cache.containsKey(scientific)) return _cache[scientific];
    try {
      final r = await http.get(
        Uri.https('api.inaturalist.org', '/v1/taxa', {'q': scientific, 'rank': 'species', 'per_page': '1'}),
        headers: _ua,
      );
      final res = (jsonDecode(r.body)['results'] as List);
      final p = res.isEmpty ? null : res.first['default_photo'];
      if (p != null && p['license_code'] != null && !'${p['license_code']}'.contains('nd')) {
        return _cache[scientific] = InatPhoto(
          p['square_url'] as String,
          p['attribution'] as String,
          '${p['license_code']}',
        );
      }
      // The species' default photo is all-rights-reserved: use an openly licensed observation photo.
      final o = await http.get(
        Uri.https('api.inaturalist.org', '/v1/observations', {
          'taxon_name': scientific,
          'photo_license': 'cc0,cc-by,cc-by-nc,cc-by-sa,cc-by-nc-sa',
          'quality_grade': 'research',
          'order_by': 'votes',
          'per_page': '1',
        }),
        headers: _ua,
      );
      final obs = jsonDecode(o.body)['results'] as List;
      final photos = obs.isEmpty ? const [] : (obs.first['photos'] as List);
      if (photos.isEmpty) return _cache[scientific] = null;
      final ph = photos.first;
      return _cache[scientific] = InatPhoto(ph['url'] as String, ph['attribution'] as String, '${ph['license_code']}');
    } catch (_) {
      return null;
    }
  }
}
