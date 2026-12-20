import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'catalog.dart';

/// Reads the bundled packs (assets/packs/index.json and each meta.json).
Future<Catalog> loadCatalog() async {
  const root = 'assets/packs';
  try {
    final index = jsonDecode(await rootBundle.loadString('$root/index.json')) as Map<String, dynamic>;
    final list = <Species>[];
    for (final row in index['species'] as List) {
      final code = (row as Map)['code'] as String;
      final meta = jsonDecode(await rootBundle.loadString('$root/$code/meta.json')) as Map<String, dynamic>;
      list.add(Species.fromJson('$root/$code', meta));
    }
    return Catalog(index['region'] as String? ?? '', list);
  } on FlutterError {
    return Catalog('', []);
  }
}
