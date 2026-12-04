import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:movekit_flutter_starter/models/exercise.dart';
import 'package:movekit_flutter_starter/services/exercise_media_resolver.dart';

void main() {
  const sampleExerciseDbPayload = <String, dynamic>{
    'count': 2,
    'source': 'https://movekit.com/catalog.json',
    'license': <String, dynamic>{
      'name': 'CC BY 4.0',
      'url': 'https://creativecommons.org/licenses/by/4.0/',
      'attribution': 'MoveKit, https://movekit.com',
      'note': 'Data only. Watermarked previews are for development and staging only.',
    },
    'about': 'MoveKit exercise catalog wrapper.',
    'exercises': <Map<String, dynamic>>[
      <String, dynamic>{
        'id': '19',
        'slug': 'barbell-bench-press',
        'name': 'Barbell Bench Press',
        'aliases': <String>['Bench Press', 'BB Bench Press', 'Flat Bench Press'],
        'primaryMuscles': <String>['Chest'],
        'secondaryMuscles': <String>['Triceps', 'Shoulders'],
        'equipment': <String>['Barbell', 'Bench'],
        'implementsNeeded': null,
        'movementPattern': <String>['Push'],
        'difficulty': 'intermediate',
        'durationSeconds': 6.67,
        'packs': <String>['Complete Pack', 'Gym Pack'],
        'url': 'https://movekit.com/exercises/barbell-bench-press',
        'poster':
            'https://previews.movekit.com/exercises/barbell-bench-press/poster-thumb.webp',
        'preview':
            'https://previews.movekit.com/exercises/barbell-bench-press/video.mp4',
      },
      <String, dynamic>{
        'id': 75,
        'slug': 'cable-row-bar-standing-row',
        'name': 'Cable Row Bar Standing Row',
        'aliases': <String>['Standing Cable Row'],
        'primaryMuscles': <String>['Back'],
        'secondaryMuscles': <String>['Biceps'],
        'equipment': <String>['Cable Machine'],
        'implementsNeeded': 1,
        'movementPattern': <String>['Pull'],
        'difficulty': 'beginner',
        'durationSeconds': 5.8,
        'packs': <String>['Complete Pack'],
        'url': 'https://movekit.com/exercises/cable-row-bar-standing-row',
        'poster':
            'https://previews.movekit.com/exercises/cable-row-bar-standing-row/poster-thumb.webp',
        'preview':
            'https://previews.movekit.com/exercises/cable-row-bar-standing-row/video.mp4',
      },
    ],
  };

  group('ExerciseCatalog JSON wrapper parsing', () {
    test('parses wrapper metadata and normalizes string and numeric IDs', () {
      final catalog =
          ExerciseCatalog.fromJsonString(jsonEncode(sampleExerciseDbPayload));

      expect(catalog.count, 2);
      expect(catalog.source, 'https://movekit.com/catalog.json');
      expect(catalog.license?.name, 'CC BY 4.0');
      expect(catalog.about, 'MoveKit exercise catalog wrapper.');
      expect(catalog.exercises.length, 2);

      final bench = catalog.exercises.first;
      expect(bench.id, '19');
      expect(bench.slug, 'barbell-bench-press');
      expect(bench.aliases, contains('BB Bench Press'));
      expect(bench.primaryMuscles, <String>['Chest']);
      expect(bench.secondaryMuscles, <String>['Triceps', 'Shoulders']);
      expect(bench.equipment, <String>['Barbell', 'Bench']);
      expect(bench.implementsNeeded, isNull);
      expect(bench.movementPattern, <String>['Push']);
      expect(bench.difficulty, 'intermediate');
      expect(bench.durationSeconds, closeTo(6.67, 0.001));

      final row = catalog.exercises[1];
      expect(row.id, '75');
      expect(row.implementsNeeded, 1);
      expect(catalog.primaryMuscles, <String>['Back', 'Chest']);
    });

    test('matches canonical name, aliases, and slug case-insensitively', () {
      final catalog = ExerciseCatalog.fromJson(sampleExerciseDbPayload);
      final bench = catalog.exercises.first;

      expect(bench.matchesQuery('bench'), isTrue);
      expect(bench.matchesQuery('BB BENCH PRESS'), isTrue);
      expect(bench.matchesQuery('barbell-bench-press'), isTrue);
      expect(bench.matchesQuery('kettlebell'), isFalse);
    });
  });

  group('ExerciseMediaResolver', () {
    test('resolves preview mode from catalog and deterministic slug fallback',
        () {
      final catalog = ExerciseCatalog.fromJson(sampleExerciseDbPayload);
      final resolver = ExerciseMediaResolver(
        mode: ExerciseMediaMode.preview,
        catalog: catalog,
      );

      expect(resolver.count, 2);

      final byExercise = resolver.resolve(catalog.exercises.first);
      expect(byExercise.id, '19');
      expect(byExercise.slug, 'barbell-bench-press');
      expect(
        byExercise.videoSource,
        'https://previews.movekit.com/exercises/barbell-bench-press/video.mp4',
      );
      expect(
        byExercise.posterSource,
        'https://previews.movekit.com/exercises/barbell-bench-press/poster-thumb.webp',
      );
      expect(byExercise.isPreview, isTrue);
      expect(byExercise.isAsset, isFalse);
      expect(byExercise.source, ExerciseMediaMode.preview);

      final byId = resolver.resolve('75');
      expect(byId.slug, 'cable-row-bar-standing-row');

      final unlisted = resolver.resolve('pull-ups');
      expect(
        unlisted.videoSource,
        'https://previews.movekit.com/exercises/pull-ups/video.mp4',
      );
      expect(unlisted.isPreview, isTrue);
    });

    test('resolves local mode from movekit import and Paid Pack ZIP metadata',
        () {
      const importCatalog = <String, dynamic>{
        'generatedBy': 'movekit-import',
        'exercises': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': '75',
            'slug': 'cable-row-bar-standing-row',
            'name': 'Cable Row Bar Standing Row',
            'files': <String, dynamic>{
              'video': <String, dynamic>{
                'path': 'assets/ex75-video-v1.mp4',
                'mediaType': 'video/mp4',
              },
              'poster': <String, dynamic>{
                'path': 'assets/ex75-poster-v1.webp',
                'mediaType': 'image/webp',
              },
            },
          },
        ],
      };

      final assetResolver = ExerciseMediaResolver(
        mode: ExerciseMediaMode.local,
        catalog: importCatalog,
        localBasePath: 'assets/movekit/assets',
      );

      final resolvedAsset = assetResolver.resolve('cable-row-bar-standing-row');
      expect(resolvedAsset.videoSource, 'assets/movekit/assets/ex75-video-v1.mp4');
      expect(
        resolvedAsset.posterSource,
        'assets/movekit/assets/ex75-poster-v1.webp',
      );
      expect(resolvedAsset.isAsset, isTrue);
      expect(resolvedAsset.isPreview, isFalse);
      expect(resolvedAsset.source, ExerciseMediaMode.local);
      expect(assetResolver.has('75'), isTrue);
      expect(assetResolver.has('barbell-bench-press'), isFalse);
      expect(
        assetResolver.missing(<Object>['cable-row-bar-standing-row', 'barbell-bench-press']),
        <String>['barbell-bench-press'],
      );

      const paidZipMetadata = <Map<String, dynamic>>[
        <String, dynamic>{
          'id': '19',
          'slug': 'barbell-bench-press',
          'name': 'Barbell Bench Press',
          'videoFile': 'barbell-bench-press.mp4',
          'posterFile': 'posters/barbell-bench-press.png',
        },
      ];

      final cdnResolver = ExerciseMediaResolver(
        mode: ExerciseMediaMode.local,
        catalog: paidZipMetadata,
        localBasePath: 'https://cdn.example.com/movekit',
      );

      final resolvedCdn = cdnResolver.resolve('19');
      expect(
        resolvedCdn.videoSource,
        'https://cdn.example.com/movekit/barbell-bench-press.mp4',
      );
      expect(
        resolvedCdn.posterSource,
        'https://cdn.example.com/movekit/posters/barbell-bench-press.png',
      );
      expect(resolvedCdn.isAsset, isFalse);
      expect(resolvedCdn.isPreview, isFalse);
    });

    test('resolves hosted mode from sync-hosted catalog and raw /v1/embeds',
        () {
      const syncHostedCatalog = <String, dynamic>{
        'generatedBy': 'movekit-sync-hosted',
        'mode': 'hosted',
        'exercises': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': '19',
            'slug': 'barbell-bench-press',
            'name': 'Barbell Bench Press',
            'files': <String, dynamic>{
              'video': <String, dynamic>{
                'url': 'https://media.movekit.com/e/tok19/video.mp4',
              },
              'poster': <String, dynamic>{
                'url': 'https://media.movekit.com/e/tok19/poster.webp',
              },
            },
          },
        ],
      };

      final hostedResolver = ExerciseMediaResolver(
        mode: ExerciseMediaMode.hosted,
        catalog: syncHostedCatalog,
      );

      final resolved = hostedResolver.resolve('barbell-bench-press');
      expect(resolved.videoSource, 'https://media.movekit.com/e/tok19/video.mp4');
      expect(
        resolved.posterSource,
        'https://media.movekit.com/e/tok19/poster.webp',
      );
      expect(resolved.isAsset, isFalse);
      expect(resolved.isPreview, isFalse);
      expect(resolved.source, ExerciseMediaMode.hosted);

      const embedsResponse = <String, dynamic>{
        'data': <Map<String, dynamic>>[
          <String, dynamic>{
            'exerciseId': '75',
            'slug': 'cable-row-bar-standing-row',
            'name': 'Cable Row Bar Standing Row',
            'video': <String, dynamic>{
              'url': 'https://media.movekit.com/e/tok75/video.mp4',
            },
            'poster': <String, dynamic>{
              'url': 'https://media.movekit.com/e/tok75/poster.webp',
            },
          },
        ],
      };

      final embedsResolver = ExerciseMediaResolver(
        mode: ExerciseMediaMode.hosted,
        catalog: embedsResponse,
      );

      final embedResolved = embedsResolver.resolve('75');
      expect(
        embedResolved.videoSource,
        'https://media.movekit.com/e/tok75/video.mp4',
      );
      expect(embedResolved.source, ExerciseMediaMode.hosted);
    });

    test('throws StateError when fallbackToPreview is enabled in release mode',
        () {
      expect(
        () => ExerciseMediaResolver(
          mode: ExerciseMediaMode.local,
          catalog: const <String, dynamic>{'exercises': <dynamic>[]},
          fallbackToPreview: true,
          isReleaseMode: true,
        ),
        throwsA(isA<StateError>()),
      );

      expect(
        () => ExerciseMediaResolver(
          mode: ExerciseMediaMode.hosted,
          catalog: const <String, dynamic>{'exercises': <dynamic>[]},
          fallbackToPreview: true,
          isReleaseMode: true,
        ),
        throwsA(isA<StateError>()),
      );

      final devResolver = ExerciseMediaResolver(
        mode: ExerciseMediaMode.local,
        catalog: const <String, dynamic>{'exercises': <dynamic>[]},
        fallbackToPreview: true,
        isReleaseMode: false,
      );

      final fallback = devResolver.resolve('barbell-bench-press');
      expect(fallback.isPreview, isTrue);
      expect(fallback.source, ExerciseMediaMode.preview);
      expect(
        fallback.videoSource,
        'https://previews.movekit.com/exercises/barbell-bench-press/video.mp4',
      );
    });

    test('throws ExerciseMediaException when media is missing in local mode',
        () {
      final resolver = ExerciseMediaResolver(
        mode: ExerciseMediaMode.local,
        catalog: const <String, dynamic>{'exercises': <dynamic>[]},
      );

      expect(
        () => resolver.resolve('barbell-bench-press'),
        throwsA(isA<ExerciseMediaException>()),
      );
    });
  });
}
