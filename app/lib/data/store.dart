import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../music/model.dart';

class TrackRow {
  final int id;
  final String title, status;
  final int birds;
  final double seconds;
  final DateTime updated;
  TrackRow(this.id, this.title, this.status, this.birds, this.seconds, this.updated);
}

/// On-device SQLite: favourites and saved tracks (project JSON).
class Store {
  Store._(this.db);
  final Database db;
  static Store? _i;
  static Store get instance => _i!;

  static Future<Store> open() async {
    final path = p.join(await getDatabasesPath(), 'pakshi.db');
    final db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE favourites(code TEXT PRIMARY KEY)');
        await db.execute(
          'CREATE TABLE tracks(id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, status TEXT, '
          'birds INTEGER, seconds REAL, updated INTEGER, json TEXT)',
        );
      },
    );
    return _i = Store._(db);
  }

  Future<Set<String>> favourites() async => (await db.query('favourites')).map((r) => r['code'] as String).toSet();

  Future<void> setFavourite(String code, bool on) async {
    if (on) {
      await db.insert('favourites', {'code': code}, conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await db.delete('favourites', where: 'code = ?', whereArgs: [code]);
    }
  }

  Future<int> saveTrack(Project pr) async {
    final row = {
      'title': pr.title,
      'status': pr.status,
      'birds': pr.lanes.map((l) => l.speciesCode).toSet().length,
      'seconds': pr.seconds,
      'updated': DateTime.now().millisecondsSinceEpoch,
      'json': pr.encode(),
    };
    if (pr.id == null) {
      pr.id = await db.insert('tracks', row);
    } else {
      await db.update('tracks', row, where: 'id = ?', whereArgs: [pr.id]);
    }
    return pr.id!;
  }

  Future<List<TrackRow>> tracks() async => (await db.query('tracks', orderBy: 'updated DESC'))
      .map(
        (r) => TrackRow(
          r['id'] as int,
          r['title'] as String,
          r['status'] as String,
          r['birds'] as int,
          (r['seconds'] as num).toDouble(),
          DateTime.fromMillisecondsSinceEpoch(r['updated'] as int),
        ),
      )
      .toList();

  Future<Project?> loadTrack(int id) async {
    final rows = await db.query('tracks', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Project.fromJson(jsonDecode(rows.first['json'] as String) as Map<String, dynamic>, id: id);
  }

  Future<void> deleteTrack(int id) => db.delete('tracks', where: 'id = ?', whereArgs: [id]);
}
