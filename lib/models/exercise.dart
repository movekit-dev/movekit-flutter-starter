import 'dart:convert';

/// License metadata attached to the public MoveKit exercise-database JSON wrapper.
class CatalogLicense {
  const CatalogLicense({
    required this.name,
    required this.url,
    required this.attribution,
    required this.note,
  });

  final String name;
  final String url;
  final String attribution;
  final String note;

  factory CatalogLicense.fromJson(Map<String, dynamic> json) {
    return CatalogLicense(
      name: (json['name'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      attribution: (json['attribution'] ?? '').toString(),
      note: (json['note'] ?? '').toString(),
    );
  }
}

/// Top-level wrapper returned by MoveKit's exercise-database JSON
/// (`{ count, source, license, about, exercises }`), `npx movekit import`,
/// `npx movekit sync-hosted`, or `/v1/embeds` payloads.
class ExerciseCatalog {
  const ExerciseCatalog({
    required this.count,
    required this.exercises,
    this.source,
    this.license,
    this.about,
  });

  final int count;
  final String? source;
  final CatalogLicense? license;
  final String? about;
  final List<Exercise> exercises;

  /// Distinct primary muscles sorted alphabetically for filter chips.
  List<String> get primaryMuscles {
    final muscles = <String>{};
    for (final exercise in exercises) {
      muscles.addAll(exercise.primaryMuscles);
    }
    final sorted = muscles.toList()..sort();
    return sorted;
  }

  factory ExerciseCatalog.fromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      return ExerciseCatalog.fromJson(decoded);
    }
    if (decoded is List<dynamic>) {
      final rows = decoded
          .whereType<Map<String, dynamic>>()
          .map(Exercise.fromJson)
          .toList(growable: false);
      return ExerciseCatalog(count: rows.length, exercises: rows);
    }
    throw const FormatException(
      'Expected MoveKit catalog JSON to be a wrapper object or exercise list.',
    );
  }

  factory ExerciseCatalog.fromJson(Map<String, dynamic> json) {
    final rawRows = json['exercises'] ?? json['data'];
    if (rawRows is! List<dynamic>) {
      throw const FormatException(
        'Expected MoveKit catalog wrapper to include an "exercises" or "data" list.',
      );
    }

    final exercises = rawRows
        .whereType<Map<String, dynamic>>()
        .map(Exercise.fromJson)
        .toList(growable: false);

    final rawLicense = json['license'];
    final license = rawLicense is Map<String, dynamic>
        ? CatalogLicense.fromJson(rawLicense)
        : null;

    final rawCount = json['count'];
    final parsedCount = rawCount is num ? rawCount.toInt() : exercises.length;

    return ExerciseCatalog(
      count: parsedCount,
      source: json['source']?.toString(),
      license: license,
      about: json['about']?.toString(),
      exercises: exercises,
    );
  }
}

/// One MoveKit exercise record.
///
/// Works identically across `movekit-dev/exercise-database`, `npx movekit import`,
/// `npx movekit sync-hosted`, Paid Pack ZIP `metadata.json`, and `/v1/embeds`.
class Exercise {
  const Exercise({
    required this.id,
    required this.slug,
    required this.name,
    this.aliases = const <String>[],
    this.primaryMuscles = const <String>[],
    this.secondaryMuscles = const <String>[],
    this.equipment = const <String>[],
    this.implementsNeeded,
    this.movementPattern = const <String>[],
    this.difficulty = 'beginner',
    this.durationSeconds = 0,
    this.packs = const <String>[],
    this.url,
    this.poster,
    this.preview,
    this.videoFile,
    this.posterFile,
    this.files,
    this.embedVideoUrl,
    this.embedPosterUrl,
  });

  /// Stable numeric-string ID shared across every MoveKit surface.
  final String id;
  final String slug;
  final String name;
  final List<String> aliases;
  final List<String> primaryMuscles;
  final List<String> secondaryMuscles;
  final List<String> equipment;
  final int? implementsNeeded;
  final List<String> movementPattern;
  final String difficulty;
  final double durationSeconds;
  final List<String> packs;
  final String? url;
  final String? poster;
  final String? preview;

  /// Optional Paid Pack ZIP metadata fields.
  final String? videoFile;
  final String? posterFile;

  /// Optional `npx movekit import` / `npx movekit sync-hosted` file map.
  final Map<String, dynamic>? files;

  /// Optional raw `GET /v1/embeds` streaming URLs.
  final String? embedVideoUrl;
  final String? embedPosterUrl;

  /// Case-insensitive match against canonical name, aliases, and slug.
  bool matchesQuery(String rawQuery) {
    final query = rawQuery.trim().toLowerCase();
    if (query.isEmpty) {
      return true;
    }
    if (name.toLowerCase().contains(query)) {
      return true;
    }
    if (slug.toLowerCase().contains(query)) {
      return true;
    }
    for (final alias in aliases) {
      if (alias.toLowerCase().contains(query)) {
        return true;
      }
    }
    return false;
  }

  factory Exercise.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'] ?? json['exerciseId'] ?? '';
    final normalizedId = rawId.toString().trim();

    String? previewUrl;
    String? posterUrl;

    final rawPreview = json['preview'];
    if (rawPreview is String) {
      previewUrl = rawPreview;
    } else if (rawPreview is Map<String, dynamic>) {
      previewUrl = rawPreview['videoUrl']?.toString();
      posterUrl = rawPreview['posterUrl']?.toString();
    }

    String? embedVideoUrl;
    String? embedPosterUrl;

    final rawPoster = json['poster'];
    if (rawPoster is String) {
      posterUrl ??= rawPoster;
    } else if (rawPoster is Map<String, dynamic>) {
      embedPosterUrl = rawPoster['url']?.toString();
    }

    final rawVideo = json['video'];
    if (rawVideo is Map<String, dynamic>) {
      embedVideoUrl = rawVideo['url']?.toString();
    }

    final rawImplements = json['implementsNeeded'];
    final implementsNeeded =
        rawImplements is num ? rawImplements.toInt() : null;

    final rawDuration = json['durationSeconds'];
    final durationSeconds = rawDuration is num ? rawDuration.toDouble() : 0.0;

    final rawFiles = json['files'];

    return Exercise(
      id: normalizedId,
      slug: (json['slug'] ?? '').toString().trim(),
      name: (json['name'] ?? '').toString().trim(),
      aliases: _stringList(json['aliases']),
      primaryMuscles: _stringList(json['primaryMuscles']),
      secondaryMuscles: _stringList(json['secondaryMuscles']),
      equipment: _stringList(json['equipment']),
      implementsNeeded: implementsNeeded,
      movementPattern: _stringList(json['movementPattern']),
      difficulty: (json['difficulty'] ?? 'beginner').toString().trim(),
      durationSeconds: durationSeconds,
      packs: _stringList(json['packs']),
      url: json['url']?.toString(),
      poster: posterUrl,
      preview: previewUrl,
      videoFile: json['videoFile']?.toString(),
      posterFile: json['posterFile']?.toString(),
      files: rawFiles is Map<String, dynamic> ? rawFiles : null,
      embedVideoUrl: embedVideoUrl,
      embedPosterUrl: embedPosterUrl,
    );
  }

  Map<String, dynamic> toResolverMap() {
    return <String, dynamic>{
      'id': id,
      'slug': slug,
      'name': name,
      if (poster != null) 'poster': poster,
      if (preview != null) 'preview': preview,
      if (videoFile != null) 'videoFile': videoFile,
      if (posterFile != null) 'posterFile': posterFile,
      if (files != null) 'files': files,
      if (embedVideoUrl != null) 'video': <String, dynamic>{'url': embedVideoUrl},
      if (embedPosterUrl != null)
        'poster': <String, dynamic>{'url': embedPosterUrl},
    };
  }

  static List<String> _stringList(Object? value) {
    if (value is! List<dynamic>) {
      return const <String>[];
    }
    return value
        .where((item) => item != null)
        .map((item) => item.toString().trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }
}
