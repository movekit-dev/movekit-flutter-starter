import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../models/exercise.dart';

/// Public CC BY 4.0 exercise-database JSON mirrored on jsDelivr CDN (no API key).
const String defaultExerciseDatabaseUrl =
    'https://cdn.jsdelivr.net/gh/movekit-dev/exercise-database@main/data/exercises.json';

/// Loads a MoveKit exercise catalog from jsDelivr CDN (preview mode) or a
/// bundled local asset (`assets/movekit/catalog.json` for local or hosted mode).
class ExerciseCatalogService {
  ExerciseCatalogService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  Future<ExerciseCatalog> fetchPreviewCatalog({
    String url = defaultExerciseDatabaseUrl,
  }) async {
    final response = await _client
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Failed to load MoveKit catalog (HTTP ${response.statusCode}).',
      );
    }
    return ExerciseCatalog.fromJsonString(response.body);
  }

  /// Load a catalog written by `npx movekit import --dir assets/movekit` or
  /// `npx movekit sync-hosted --dir assets/movekit`.
  Future<ExerciseCatalog> loadBundledCatalog({
    String assetPath = 'assets/movekit/catalog.json',
  }) async {
    final raw = await rootBundle.loadString(assetPath);
    return ExerciseCatalog.fromJsonString(raw);
  }

  void dispose() {
    _client.close();
  }
}
