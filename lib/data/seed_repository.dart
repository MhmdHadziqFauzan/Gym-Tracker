import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/catalog.dart';
import '../domain/program.dart';

/// Loads the read-only data bundled in `assets/seed/`. Works offline and
/// without sign-in.
class SeedRepository {
  SeedRepository(this._bundle);

  final AssetBundle _bundle;

  Future<Catalog> loadCatalog() async {
    final equipment = await _loadList('assets/seed/equipment.json');
    final exercises = await _loadList('assets/seed/exercises.json');
    return Catalog(
      equipment: [for (final e in equipment) Equipment.fromJson(e)],
      exercises: [for (final e in exercises) Exercise.fromJson(e)],
    );
  }

  Future<ProgramSeed> loadProgram() async {
    final raw = await _bundle.loadString('assets/seed/program.json');
    return ProgramSeed.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<List<Map<String, dynamic>>> _loadList(String path) async {
    final raw = await _bundle.loadString(path);
    return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
  }
}
