import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/settings/api_config.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';
import 'unwrap_animation.dart';

/// Restore the session while the logo unwraps. Do not silently downgrade an
/// existing account to guest mode when the network is temporarily unavailable.
class StartupGate extends StatefulWidget {
  const StartupGate({
    super.key,
    required this.child,
    this.restore = restoreSession,
    this.requiresSecureOrigin = kReleaseMode,
    this.playAnimation = true,
  });

  final Widget child;
  final Future<void> Function() restore;
  final bool requiresSecureOrigin;
  final bool playAnimation;

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    // Include a comfortable hold on the finished wordmark.
    duration: unwrapAnimationDuration,
  );
  bool _started = false;
  bool _loading = true;
  bool _ready = false;

  bool get _configured =>
      !widget.requiresSecureOrigin || validReleaseOrigin(apiBase);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reducedMotion =
        MediaQuery.disableAnimationsOf(context) || !widget.playAnimation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start(reducedMotion);
    });
  }

  Future<void> _start(bool reducedMotion) async {
    if (!_configured) {
      _animation.value = 1;
      setState(() => _loading = false);
      return;
    }
    if (reducedMotion) _animation.value = 1;
    final animation = reducedMotion
        ? Future<void>.value()
        : _animation.forward().orCancel;
    try {
      await Future.wait<void>([animation, widget.restore()]);
      if (!mounted) return;
      setState(() {
        _ready = !sessionRestoreFailed.value;
        _loading = false;
      });
    } on TickerCanceled {
      // The widget was disposed while the launch animation ran.
    } catch (_) {
      if (mounted) {
        sessionRestoreFailed.value = true;
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _retry() async {
    if (_loading) return;
    setState(() => _loading = true);
    await _start(true);
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion =
        MediaQuery.disableAnimationsOf(context) || !widget.playAnimation;
    return AnimatedSwitcher(
      duration: reducedMotion
          ? Duration.zero
          : const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: _ready
          ? KeyedSubtree(key: const ValueKey('home'), child: widget.child)
          : KeyedSubtree(
              key: const ValueKey('startup'),
              child: _buildSplash(context),
            ),
    );
  }

  Widget _buildSplash(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: AppColors.forest,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  UnwrapAnimation(progress: _animation),
                  const SizedBox(height: 24),
                  if (!_configured)
                    Text(
                      l10n.releaseConfigurationError,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.ivory),
                    )
                  else if (_loading)
                    SizedBox(
                      width: 28,
                      height: 28,
                      // Keep the focus on the wordmark during the animation.
                      // Show a spinner only if the session is still loading.
                      child: AnimatedBuilder(
                        animation: _animation,
                        builder: (context, _) => _animation.isCompleted
                            ? const CircularProgressIndicator(
                                color: AppColors.sand,
                                strokeWidth: 2,
                              )
                            : const SizedBox.shrink(),
                      ),
                    )
                  else ...[
                    Text(
                      l10n.authRestoreFailed,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.ivory),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.sand,
                        foregroundColor: AppColors.forest,
                      ),
                      onPressed: _retry,
                      child: Text(l10n.authRetry),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _ready = true),
                      child: Text(
                        l10n.startupContinueOffline,
                        style: const TextStyle(color: AppColors.ivory),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
