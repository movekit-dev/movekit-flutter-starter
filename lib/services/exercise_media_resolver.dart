import 'package:flutter/foundation.dart';

import '../models/exercise.dart';

/// Delivery mode for MoveKit exercise media, mirroring `movekit@0.2.0`.
enum ExerciseMediaMode {
  /// Watermarked 480p previews on `previews.movekit.com` (dev/staging only).
  preview,

  /// Self-hosted files from `npx movekit import`, a Paid Pack ZIP, or your CDN.
  local,

  /// Clean streaming URLs from MoveKit Hosted (`npx movekit sync-hosted` or `/v1/embeds`).
  hosted,
}

/// Resolved video and poster sources for one MoveKit exercise.
class ResolvedExerciseMedia {
  const ResolvedExerciseMedia({
    required this.id,
    required this.slug,
    required this.videoSource,
    required this.posterSource,
    required this.isAsset,
    required this.isPreview,
    required this.source,
  });

  final String? id;
  final String slug;

  /// Network URL (`https://...`) or bundled Flutter asset path (`assets/...`).
  final String videoSource;

  /// Network URL (`https://...`) or bundled Flutter asset path (`assets/...`).
  final String posterSource;

  /// True when [videoSource] and [posterSource] are bundled Flutter asset paths.
  final bool isAsset;

  /// True when pointing to watermarked evaluation previews on `previews.movekit.com`.
  final bool isPreview;

  final ExerciseMediaMode source;
}

/// Thrown when a requested exercise has no licensed media for the active mode.
class ExerciseMediaException implements Exception {
  const ExerciseMediaException(this.message, {this.code = 'asset_not_licensed'});

  final String code;
  final String message;

  @override
  String toString() => 'ExerciseMediaException($code): $message';
}

/// Unified `"preview" | "local" | "hosted"` exercise media resolver matching
/// `createExerciseMediaResolver` from the official `movekit@0.2.0` package.
///
/// Accepts any MoveKit catalogue format:
/// - `exercise-database` (`data/exercises.json`) or `https://movekit.com/catalog.json`
/// - `npx movekit import --dir assets/movekit` (`catalog.json`)
/// - `npx movekit sync-hosted --dir assets/movekit` (`catalog.json`)
/// - Paid Pack ZIP `metadata.json` (bare list with `videoFile` / `posterFile`)
/// - Raw `GET /v1/embeds` or `GET /v1/exercises` `{ data: [...] }` responses
class ExerciseMediaResolver {
  ExerciseMediaResolver({
    required this.mode,
    Object? catalog,
    this.localBasePath = 'assets/movekit/assets',
    this.flattenLocalPaths,
    this.previewsOrigin = 'https://previews.movekit.com',
    this.fallbackToPreview = false,
    bool? isReleaseMode,
  }) : _isReleaseMode = isReleaseMode ?? kReleaseMode {
    if (fallbackToPreview &&
        _isReleaseMode &&
        mode != ExerciseMediaMode.preview) {
      throw StateError(
        'movekit: fallbackToPreview is disabled in release mode (kReleaseMode). '
        'Watermarked previews on previews.movekit.com are for development and staging only. '
        'Import or sync the missing exercises with MOVEKIT_API_KEY, or disable fallbackToPreview.',
      );
    }

    for (final row in _extractRows(catalog)) {
      final slug = row['slug']?.toString().trim();
      if (slug != null && slug.isNotEmpty) {
        _bySlug[slug.toLowerCase()] = row;
      }
      final rawId = row['id'] ?? row['exerciseId'];
      if (rawId != null) {
        final id = rawId.toString().trim();
        if (id.isNotEmpty) {
          _byId[id] = row;
        }
      }
    }
  }

  final ExerciseMediaMode mode;
  final String localBasePath;
  final bool? flattenLocalPaths;
  final String previewsOrigin;
  final bool fallbackToPreview;
  final bool _isReleaseMode;

  final Map<String, Map<String, dynamic>> _bySlug =
      <String, Map<String, dynamic>>{};
  final Map<String, Map<String, dynamic>> _byId =
      <String, Map<String, dynamic>>{};

  /// Number of indexed exercises in the loaded catalog.
  int get count => _bySlug.length >= _byId.length ? _bySlug.length : _byId.length;

  /// Resolve video and poster sources for an [Exercise], slug, numeric ID, or JSON map.
  ResolvedExerciseMedia resolve(Object exerciseOrKey) {
    final lookup = _normalizeLookup(exerciseOrKey);
    if (lookup.raw.isEmpty) {
      throw ArgumentError(
        'movekit: resolve() requires an Exercise, slug, id, or map.',
      );
    }

    final entry = _findEntry(lookup);
    final direct = _mediaForEntry(entry, lookup);
    if (direct != null) {
      return ResolvedExerciseMedia(
        id: _extractEntryId(entry) ?? lookup.id,
        slug: _extractEntrySlug(entry) ?? lookup.slug ?? lookup.raw,
        videoSource: direct.videoSource,
        posterSource: direct.posterSource,
        isAsset: direct.isAsset,
        isPreview: direct.isPreview,
        source: direct.source,
      );
    }

    if (fallbackToPreview && !_isReleaseMode) {
      final fallbackSlug = _extractEntrySlug(entry) ??
          lookup.slug ??
          (!_isNumeric(lookup.raw) ? lookup.raw : null);
      final preview = _resolvePreviewSources(entry, fallbackSlug);
      if (preview != null) {
        return ResolvedExerciseMedia(
          id: _extractEntryId(entry) ?? lookup.id,
          slug: fallbackSlug ?? lookup.raw,
          videoSource: preview.videoSource,
          posterSource: preview.posterSource,
          isAsset: false,
          isPreview: true,
          source: ExerciseMediaMode.preview,
        );
      }
    }

    final hint = mode == ExerciseMediaMode.hosted
        ? 'Run `npx movekit sync-hosted --dir assets/movekit` with MOVEKIT_API_KEY and an active MoveKit Hosted add-on'
        : 'Run `npx movekit import --dir assets/movekit` with MOVEKIT_API_KEY or pass a Paid Pack ZIP metadata.json';
    final slugForLink = _extractEntrySlug(entry) ??
        lookup.slug ??
        (!_isNumeric(lookup.raw) ? lookup.raw : null);
    final urlHint = slugForLink != null
        ? ' Purchase or inspect at https://movekit.com/exercises/$slugForLink.'
        : '';

    throw ExerciseMediaException(
      'movekit: no ${mode.name} media found for "${lookup.raw}". $hint.$urlHint',
    );
  }

  /// Returns true when the active [mode] has media for [exerciseOrKey].
  bool has(Object exerciseOrKey) {
    final lookup = _normalizeLookup(exerciseOrKey);
    if (lookup.raw.isEmpty) {
      return false;
    }
    final entry = _findEntry(lookup);
    return _mediaForEntry(entry, lookup) != null;
  }

  /// Returns the slugs or keys from [exercisesOrKeys] missing in the active [mode].
  List<String> missing(Iterable<Object> exercisesOrKeys) {
    final result = <String>[];
    for (final item in exercisesOrKeys) {
      if (!has(item)) {
        final lookup = _normalizeLookup(item);
        result.add(lookup.slug ?? lookup.raw);
      }
    }
    return result;
  }

  List<Map<String, dynamic>> _extractRows(Object? catalog) {
    if (catalog == null) {
      return const <Map<String, dynamic>>[];
    }
    if (catalog is ExerciseCatalog) {
      return catalog.exercises
          .map((exercise) => exercise.toResolverMap())
          .toList(growable: false);
    }
    if (catalog is List<dynamic>) {
      return catalog.map(_asRowMap).whereType<Map<String, dynamic>>().toList();
    }
    if (catalog is Map<String, dynamic>) {
      final rows = catalog['exercises'] ?? catalog['data'];
      if (rows is List<dynamic>) {
        return rows.map(_asRowMap).whereType<Map<String, dynamic>>().toList();
      }
    }
    throw ArgumentError(
      'movekit: ExerciseMediaResolver expected catalog to be an ExerciseCatalog, '
      'a List, or a Map with "exercises" or "data".',
    );
  }

  Map<String, dynamic>? _asRowMap(Object? item) {
    if (item is Exercise) {
      return item.toResolverMap();
    }
    if (item is Map<String, dynamic>) {
      return item;
    }
    return null;
  }

  _LookupKey _normalizeLookup(Object input) {
    if (input is Exercise) {
      final slug = input.slug.trim();
      final id = input.id.trim();
      return _LookupKey(
        key: (slug.isNotEmpty ? slug : id).toLowerCase(),
        raw: slug.isNotEmpty ? slug : id,
        slug: slug.isNotEmpty ? slug : null,
        id: id.isNotEmpty ? id : null,
        inlineEntry: input.toResolverMap(),
      );
    }
    if (input is String || input is int) {
      final trimmed = input.toString().trim();
      return _LookupKey(
        key: trimmed.toLowerCase(),
        raw: trimmed,
        slug: null,
        id: null,
      );
    }
    if (input is Map<String, dynamic>) {
      final rawSlug = input['slug']?.toString().trim();
      final slug = rawSlug != null && rawSlug.isNotEmpty ? rawSlug : null;
      final rawId = input['id'] ?? input['exerciseId'];
      final trimmedId = rawId?.toString().trim();
      final id = trimmedId != null && trimmedId.isNotEmpty ? trimmedId : null;
      final raw = slug ?? id ?? '';
      return _LookupKey(
        key: raw.toLowerCase(),
        raw: raw,
        slug: slug,
        id: id,
        inlineEntry: input,
      );
    }
    return const _LookupKey(key: '', raw: '', slug: null, id: null);
  }

  Map<String, dynamic>? _findEntry(_LookupKey lookup) {
    if (lookup.slug != null && _bySlug.containsKey(lookup.slug!.toLowerCase())) {
      return _bySlug[lookup.slug!.toLowerCase()];
    }
    if (lookup.id != null && _byId.containsKey(lookup.id)) {
      return _byId[lookup.id];
    }
    if (lookup.key.isNotEmpty && _bySlug.containsKey(lookup.key)) {
      return _bySlug[lookup.key];
    }
    if (lookup.raw.isNotEmpty && _byId.containsKey(lookup.raw)) {
      return _byId[lookup.raw];
    }
    return lookup.inlineEntry;
  }

  _ResolvedSources? _mediaForEntry(
    Map<String, dynamic>? entry,
    _LookupKey lookup,
  ) {
    switch (mode) {
      case ExerciseMediaMode.preview:
        final fallbackSlug = lookup.slug ??
            (lookup.key.isNotEmpty && !_isNumeric(lookup.key)
                ? lookup.key
                : null);
        return _resolvePreviewSources(entry, fallbackSlug);
      case ExerciseMediaMode.local:
        return _resolveLocalSources(entry);
      case ExerciseMediaMode.hosted:
        return _resolveHostedSources(entry);
    }
  }

  _ResolvedSources? _resolvePreviewSources(
    Map<String, dynamic>? entry,
    String? fallbackSlug,
  ) {
    final slug = _extractEntrySlug(entry) ?? fallbackSlug;
    if (entry != null) {
      final rawPreview = entry['preview'];
      final rawPoster = entry['poster'];
      if (rawPreview is String && rawPoster is String) {
        return _ResolvedSources(
          videoSource: rawPreview,
          posterSource: rawPoster,
          isAsset: false,
          isPreview: true,
          source: ExerciseMediaMode.preview,
        );
      }
      if (rawPreview is Map<String, dynamic>) {
        final videoUrl = rawPreview['videoUrl'];
        final posterUrl = rawPreview['posterUrl'];
        if (videoUrl is String && posterUrl is String) {
          return _ResolvedSources(
            videoSource: videoUrl,
            posterSource: posterUrl,
            isAsset: false,
            isPreview: true,
            source: ExerciseMediaMode.preview,
          );
        }
      }
    }
    if (slug == null || slug.isEmpty) {
      return null;
    }
    final origin = _trimTrailingSlashes(previewsOrigin);
    final encodedSlug = Uri.encodeComponent(slug);
    return _ResolvedSources(
      videoSource: '$origin/exercises/$encodedSlug/video.mp4',
      posterSource: '$origin/exercises/$encodedSlug/poster-thumb.webp',
      isAsset: false,
      isPreview: true,
      source: ExerciseMediaMode.preview,
    );
  }

  _ResolvedSources? _resolveLocalSources(Map<String, dynamic>? entry) {
    if (entry == null) {
      return null;
    }

    // Format 1: `npx movekit import` (`files.video.path`, `files.poster.path`)
    final files = entry['files'];
    if (files is Map<String, dynamic>) {
      final video = files['video'];
      final poster = files['poster'];
      final videoPath = video is Map<String, dynamic> ? video['path'] : null;
      final posterPath = poster is Map<String, dynamic> ? poster['path'] : null;
      if (videoPath is String && posterPath is String) {
        if (localBasePath.isEmpty) {
          return _ResolvedSources(
            videoSource: videoPath,
            posterSource: posterPath,
            isAsset: !_isNetworkUrl(videoPath),
            isPreview: false,
            source: ExerciseMediaMode.local,
          );
        }
        final videoPart =
            flattenLocalPaths == false ? videoPath : _basenameOf(videoPath);
        final posterPart =
            flattenLocalPaths == false ? posterPath : _basenameOf(posterPath);
        final resolvedVideo = _joinPath(localBasePath, videoPart);
        final resolvedPoster = _joinPath(localBasePath, posterPart);
        return _ResolvedSources(
          videoSource: resolvedVideo,
          posterSource: resolvedPoster,
          isAsset: !_isNetworkUrl(resolvedVideo),
          isPreview: false,
          source: ExerciseMediaMode.local,
        );
      }
    }

    // Format 2: Paid Pack ZIP `metadata.json` (`videoFile`, `posterFile`)
    final videoFile = entry['videoFile'];
    final posterFile = entry['posterFile'];
    if (videoFile is String && posterFile is String) {
      final videoPart =
          flattenLocalPaths == true ? _basenameOf(videoFile) : videoFile;
      final posterPart =
          flattenLocalPaths == true ? _basenameOf(posterFile) : posterFile;
      final resolvedVideo = _joinPath(localBasePath, videoPart);
      final resolvedPoster = _joinPath(localBasePath, posterPart);
      return _ResolvedSources(
        videoSource: resolvedVideo,
        posterSource: resolvedPoster,
        isAsset: !_isNetworkUrl(resolvedVideo),
        isPreview: false,
        source: ExerciseMediaMode.local,
      );
    }

    return null;
  }

  _ResolvedSources? _resolveHostedSources(Map<String, dynamic>? entry) {
    if (entry == null) {
      return null;
    }

    // Format 1: `npx movekit sync-hosted` (`files.video.url`, `files.poster.url`)
    final files = entry['files'];
    if (files is Map<String, dynamic>) {
      final video = files['video'];
      final poster = files['poster'];
      final videoUrl = video is Map<String, dynamic> ? video['url'] : null;
      final posterUrl = poster is Map<String, dynamic> ? poster['url'] : null;
      if (videoUrl is String && posterUrl is String) {
        return _ResolvedSources(
          videoSource: videoUrl,
          posterSource: posterUrl,
          isAsset: false,
          isPreview: false,
          source: ExerciseMediaMode.hosted,
        );
      }
    }

    // Format 2: raw `GET /v1/embeds` record (`video.url`, `poster.url`)
    final video = entry['video'];
    final poster = entry['poster'];
    final embedVideo = video is Map<String, dynamic> ? video['url'] : null;
    final embedPoster = poster is Map<String, dynamic> ? poster['url'] : null;
    if (embedVideo is String && embedPoster is String) {
      return _ResolvedSources(
        videoSource: embedVideo,
        posterSource: embedPoster,
        isAsset: false,
        isPreview: false,
        source: ExerciseMediaMode.hosted,
      );
    }

    return null;
  }

  static String? _extractEntryId(Map<String, dynamic>? entry) {
    if (entry == null) {
      return null;
    }
    final raw = entry['id'] ?? entry['exerciseId'];
    if (raw == null) {
      return null;
    }
    final trimmed = raw.toString().trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _extractEntrySlug(Map<String, dynamic>? entry) {
    if (entry == null) {
      return null;
    }
    final raw = entry['slug'];
    if (raw is! String) {
      return null;
    }
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static bool _isNumeric(String value) => RegExp(r'^\d+$').hasMatch(value);

  static bool _isNetworkUrl(String value) {
    return value.startsWith('https://') || value.startsWith('http://');
  }

  static String _trimTrailingSlashes(String value) {
    return value.replaceFirst(RegExp(r'/+$'), '');
  }

  static String _joinPath(String base, String rel) {
    final cleanRel = rel.replaceFirst(RegExp(r'^\.?/+'), '');
    if (base.isEmpty) {
      return cleanRel;
    }
    return '${_trimTrailingSlashes(base)}/$cleanRel';
  }

  static String _basenameOf(String filePath) {
    final normalized = filePath.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }
}

class _LookupKey {
  const _LookupKey({
    required this.key,
    required this.raw,
    required this.slug,
    required this.id,
    this.inlineEntry,
  });

  final String key;
  final String raw;
  final String? slug;
  final String? id;
  final Map<String, dynamic>? inlineEntry;
}

class _ResolvedSources {
  const _ResolvedSources({
    required this.videoSource,
    required this.posterSource,
    required this.isAsset,
    required this.isPreview,
    required this.source,
  });

  final String videoSource;
  final String posterSource;
  final bool isAsset;
  final bool isPreview;
  final ExerciseMediaMode source;
}
