// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/exercise.dart';
import '../services/exercise_media_resolver.dart';

/// Displays one MoveKit exercise card with a muted, looping 16:9 video player,
/// exact first-frame poster fallback, muscles, equipment, and difficulty pill.
///
/// Only initializes a [VideoPlayerController] when [isActive] is true, and
/// disposes it immediately when scrolled away or deactivated so long lists
/// never leak hardware decoders.
class ExerciseVideoCard extends StatefulWidget {
  const ExerciseVideoCard({
    super.key,
    required this.exercise,
    required this.media,
    required this.isActive,
    required this.onTap,
  });

  final Exercise exercise;
  final ResolvedExerciseMedia media;
  final bool isActive;
  final VoidCallback onTap;

  @override
  State<ExerciseVideoCard> createState() => _ExerciseVideoCardState();
}

class _ExerciseVideoCardState extends State<ExerciseVideoCard> {
  VideoPlayerController? _controller;
  bool _isPlaying = false;
  bool _failed = false;
  bool _reduceMotion = false;
  bool _userTapped = false;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) {
      _mountController();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncPlayback();
  }

  @override
  void didUpdateWidget(covariant ExerciseVideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sourceChanged =
        oldWidget.media.videoSource != widget.media.videoSource ||
            oldWidget.media.isAsset != widget.media.isAsset;

    if (!widget.isActive) {
      _disposeController();
      return;
    }

    if (!oldWidget.isActive || sourceChanged) {
      _disposeController();
      _mountController();
    } else {
      _syncPlayback();
    }
  }

  void _mountController() {
    _failed = false;
    _isPlaying = false;

    final options = VideoPlayerOptions(mixWithOthers: true);
    final controller = widget.media.isAsset
        ? VideoPlayerController.asset(
            widget.media.videoSource,
            videoPlayerOptions: options,
          )
        : VideoPlayerController.networkUrl(
            Uri.parse(widget.media.videoSource),
            videoPlayerOptions: options,
          );

    _controller = controller;
    controller.addListener(_onControllerUpdate);
    controller.setLooping(true);
    controller.setVolume(0);

    controller.initialize().then((_) {
      if (!mounted || _controller != controller) {
        return;
      }
      setState(() {});
      _syncPlayback();
    }).catchError((Object _) {
      if (!mounted || _controller != controller) {
        return;
      }
      setState(() {
        _failed = true;
        _isPlaying = false;
      });
    });
  }

  void _disposeController() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerUpdate);
      controller.dispose();
    }
    _isPlaying = false;
    _failed = false;
  }

  void _onControllerUpdate() {
    final controller = _controller;
    if (controller == null || !mounted) {
      return;
    }
    final value = controller.value;
    if (value.hasError && !_failed) {
      setState(() {
        _failed = true;
        _isPlaying = false;
      });
      return;
    }
    if (value.isPlaying != _isPlaying) {
      setState(() => _isPlaying = value.isPlaying);
    }
  }

  void _syncPlayback() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _failed) {
      return;
    }
    if (widget.isActive && (!_reduceMotion || _userTapped)) {
      controller.play();
    } else {
      controller.pause();
    }
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final exercise = widget.exercise;
    final controller = _controller;
    final videoReady =
        controller != null && controller.value.isInitialized && !_failed;

    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: widget.isActive
              ? colors.primary.withAlpha(115)
              : colors.outlineVariant,
        ),
      ),
      child: InkWell(
        onTap: () {
          _userTapped = true;
          widget.onTap();
          _syncPlayback();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: '${exercise.name} exercise animation',
              image: true,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Container(
                  color: colors.surfaceContainerHighest,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (videoReady)
                        FittedBox(
                          fit: BoxFit.contain,
                          child: SizedBox(
                            width: controller.value.size.width > 0
                                ? controller.value.size.width
                                : 16,
                            height: controller.value.size.height > 0
                                ? controller.value.size.height
                                : 9,
                            child: VideoPlayer(controller),
                          ),
                        ),
                      if (!videoReady || !_isPlaying)
                        _ExercisePoster(
                          posterSource: widget.media.posterSource,
                          isAsset: widget.media.isAsset,
                          fallbackTitle: exercise.name,
                        ),
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Row(
                          children: [
                            if (widget.media.isPreview)
                              _OverlayPill(
                                label: 'Preview',
                                background: Colors.black.withAlpha(166),
                              ),
                            if (!widget.isActive) ...[
                              if (widget.media.isPreview)
                                const SizedBox(width: 6),
                              _OverlayPill(
                                label: 'Tap to play',
                                background: Colors.black.withAlpha(140),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (exercise.durationSeconds > 0)
                        Positioned(
                          right: 10,
                          bottom: 10,
                          child: _OverlayPill(
                            label:
                                '${exercise.durationSeconds.toStringAsFixed(1)}s',
                            background: Colors.black.withAlpha(166),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          exercise.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _DifficultyBadge(difficulty: exercise.difficulty),
                    ],
                  ),
                  if (exercise.aliases.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      exercise.aliases.take(2).join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final muscle in exercise.primaryMuscles)
                        _MetaTag(
                          label: muscle,
                          background: colors.primaryContainer,
                          foreground: colors.onPrimaryContainer,
                        ),
                      for (final muscle in exercise.secondaryMuscles)
                        _MetaTag(
                          label: muscle,
                          background: colors.surfaceContainerHighest,
                          foreground: colors.onSurfaceVariant,
                        ),
                      for (final equip in exercise.equipment)
                        _MetaTag(
                          label: exercise.implementsNeeded == 2 &&
                                  (equip == 'Dumbbell' || equip == 'Kettlebell')
                              ? '$equip x2'
                              : equip,
                          background: colors.secondaryContainer,
                          foreground: colors.onSecondaryContainer,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExercisePoster extends StatelessWidget {
  const _ExercisePoster({
    required this.posterSource,
    required this.isAsset,
    required this.fallbackTitle,
  });

  final String posterSource;
  final bool isAsset;
  final String fallbackTitle;

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          fallbackTitle,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );

    if (posterSource.isEmpty) {
      return fallback;
    }

    if (isAsset) {
      return Image.asset(
        posterSource,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => fallback,
      );
    }

    return Image.network(
      posterSource,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => fallback,
    );
  }
}

class _OverlayPill extends StatelessWidget {
  const _OverlayPill({
    required this.label,
    required this.background,
  });

  final String label;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _DifficultyBadge extends StatelessWidget {
  const _DifficultyBadge({required this.difficulty});

  final String difficulty;

  @override
  Widget build(BuildContext context) {
    final normalized = difficulty.toLowerCase();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color bg;
    final Color fg;
    if (normalized == 'advanced') {
      bg = isDark ? const Color(0xFF451A1A) : const Color(0xFFFEE2E2);
      fg = isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
    } else if (normalized == 'intermediate') {
      bg = isDark ? const Color(0xFF422C0E) : const Color(0xFFFEF3C7);
      fg = isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309);
    } else {
      bg = isDark ? const Color(0xFF0E3A2A) : const Color(0xFFD1FAE5);
      fg = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857);
    }

    final display = normalized.isEmpty
        ? 'Beginner'
        : '${normalized[0].toUpperCase()}${normalized.substring(1)}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        display,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _MetaTag extends StatelessWidget {
  const _MetaTag({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
