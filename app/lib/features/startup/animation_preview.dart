import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';
import 'unwrap_animation.dart';

/// Preview the actual startup animation without reloading the session.
class AnimationPreview extends StatefulWidget {
  const AnimationPreview({super.key});

  @override
  State<AnimationPreview> createState() => _AnimationPreviewState();
}

class _AnimationPreviewState extends State<AnimationPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: unwrapAnimationDuration,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  void _replay() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return AlertDialog(
      title: Text(l10n.startupAnimationPreview),
      content: Container(
        decoration: BoxDecoration(
          color: AppColors.forest,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: UnwrapAnimation(progress: _controller),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: reducedMotion ? null : _replay,
          icon: const Icon(Icons.replay),
          label: Text(l10n.startupAnimationReplay),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}
