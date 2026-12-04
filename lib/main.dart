// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'models/exercise.dart';
import 'services/exercise_catalog_service.dart';
import 'services/exercise_media_resolver.dart';
import 'widgets/exercise_video_card.dart';

/// Switch media delivery in one line when moving from dev previews to production:
/// - ExerciseMediaMode.preview: live watermarked previews (dev/staging only, no key)
/// - ExerciseMediaMode.local: bundled clips from `npx movekit import --dir assets/movekit`
/// - ExerciseMediaMode.hosted: streaming URLs from `npx movekit sync-hosted --dir assets/movekit`
const ExerciseMediaMode activeMediaMode = ExerciseMediaMode.preview;

void main() {
  runApp(const MoveKitStarterApp());
}

class MoveKitStarterApp extends StatefulWidget {
  const MoveKitStarterApp({super.key});

  @override
  State<MoveKitStarterApp> createState() => _MoveKitStarterAppState();
}

class _MoveKitStarterAppState extends State<MoveKitStarterApp> {
  ThemeMode _themeMode = ThemeMode.system;

  void _toggleTheme() {
    setState(() {
      if (_themeMode == ThemeMode.dark) {
        _themeMode = ThemeMode.light;
      } else {
        _themeMode = ThemeMode.dark;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MoveKit Exercise Library',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0EA5E9),
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF38BDF8),
          brightness: Brightness.dark,
        ),
      ),
      home: ExerciseBrowserScreen(
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class ExerciseBrowserScreen extends StatefulWidget {
  const ExerciseBrowserScreen({
    super.key,
    required this.onToggleTheme,
  });

  final VoidCallback onToggleTheme;

  @override
  State<ExerciseBrowserScreen> createState() => _ExerciseBrowserScreenState();
}

class _ExerciseBrowserScreenState extends State<ExerciseBrowserScreen> {
  final ExerciseCatalogService _catalogService = ExerciseCatalogService();
  final TextEditingController _searchController = TextEditingController();

  ExerciseCatalog? _catalog;
  ExerciseMediaResolver? _resolver;
  String? _error;
  bool _loading = true;
  String _query = '';
  String? _selectedMuscle;
  String? _activeExerciseId;

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final catalog = activeMediaMode == ExerciseMediaMode.preview
          ? await _catalogService.fetchPreviewCatalog()
          : await _catalogService.loadBundledCatalog();

      final resolver = ExerciseMediaResolver(
        mode: activeMediaMode,
        catalog: catalog,
        localBasePath: 'assets/movekit/assets',
      );

      if (!mounted) {
        return;
      }
      setState(() {
        _catalog = catalog;
        _resolver = resolver;
        _activeExerciseId =
            catalog.exercises.isNotEmpty ? catalog.exercises.first.id : null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  List<Exercise> get _filteredExercises {
    final catalog = _catalog;
    if (catalog == null) {
      return const <Exercise>[];
    }
    return catalog.exercises.where((exercise) {
      if (_selectedMuscle != null &&
          !exercise.primaryMuscles.contains(_selectedMuscle)) {
        return false;
      }
      return exercise.matchesQuery(_query);
    }).toList(growable: false);
  }

  void _syncActiveCard(List<Exercise> visible) {
    if (visible.isEmpty) {
      _activeExerciseId = null;
      return;
    }
    final stillPresent = visible.any((item) => item.id == _activeExerciseId);
    if (!stillPresent) {
      _activeExerciseId = visible.first.id;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _catalogService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final filtered = _filteredExercises;
    final muscles = _catalog?.primaryMuscles ?? const <String>[];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('MoveKit Exercises'),
            if (_catalog != null)
              Text(
                '${filtered.length} of ${_catalog!.count} exercises (${activeMediaMode.name} mode)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Toggle light or dark theme',
            onPressed: widget.onToggleTheme,
            icon: Icon(
              theme.brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search name or alias (e.g. Bench Press, RDL, Pull Ups)',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _query = '';
                            _syncActiveCard(_filteredExercises);
                          });
                        },
                        icon: const Icon(Icons.close),
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                isDense: true,
              ),
              onChanged: (value) {
                setState(() {
                  _query = value;
                  _syncActiveCard(_filteredExercises);
                });
              },
            ),
          ),
          if (muscles.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: muscles.length + 1,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return FilterChip(
                      label: const Text('All'),
                      selected: _selectedMuscle == null,
                      onSelected: (_) {
                        setState(() {
                          _selectedMuscle = null;
                          _syncActiveCard(_filteredExercises);
                        });
                      },
                    );
                  }
                  final muscle = muscles[index - 1];
                  return FilterChip(
                    label: Text(muscle),
                    selected: _selectedMuscle == muscle,
                    onSelected: (selected) {
                      setState(() {
                        _selectedMuscle = selected ? muscle : null;
                        _syncActiveCard(_filteredExercises);
                      });
                    },
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: _buildBody(filtered),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(List<Exercise> filtered) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Could not load exercises',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loadCatalog,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (filtered.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No exercises match your search.'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {
                _searchController.clear();
                setState(() {
                  _query = '';
                  _selectedMuscle = null;
                  _syncActiveCard(_filteredExercises);
                });
              },
              child: const Text('Clear filters'),
            ),
          ],
        ),
      );
    }

    final resolver = _resolver!;

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: filtered.length,
      separatorBuilder: (context, index) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final exercise = filtered[index];
        final media = resolver.resolve(exercise);
        return ExerciseVideoCard(
          key: ValueKey<String>(exercise.id),
          exercise: exercise,
          media: media,
          isActive: exercise.id == _activeExerciseId,
          onTap: () {
            setState(() {
              _activeExerciseId =
                  _activeExerciseId == exercise.id ? null : exercise.id;
            });
          },
        );
      },
    );
  }
}
