import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class CarePointLogoAsset extends StatelessWidget {
  final double size;
  final double cornerRadius;

  const CarePointLogoAsset({super.key, this.size = 88, this.cornerRadius = 22});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(cornerRadius),
      child: Image.asset(
        'assets/logo/carepoint_logo.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}

/// Smooth combined fade + gentle slide page route for healthcare transitions.
class CarePointPageRoute<T> extends PageRouteBuilder<T> {
  CarePointPageRoute({required WidgetBuilder builder, super.settings})
    : super(
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.03, 0.015),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      );
}

/// Shows an animated scale + fade dialog across CarePoint screens.
Future<T?> showCarePointDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: AppTheme.darkText.withValues(alpha: 0.42),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) => builder(dialogContext),
    transitionBuilder: (dialogContext, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.93, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Interactive tap + hover micro-animation wrapper for cards, buttons, and tiles.
class AnimatedScaleTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;

  const AnimatedScaleTap({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius,
  });

  @override
  State<AnimatedScaleTap> createState() => _AnimatedScaleTapState();
}

class _AnimatedScaleTapState extends State<AnimatedScaleTap> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scale = _pressed ? 0.975 : (_hovered ? 1.008 : 1.0);
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : MouseCursor.defer,
      onEnter: widget.onTap == null
          ? null
          : (_) => setState(() => _hovered = true),
      onExit: widget.onTap == null
          ? null
          : (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapDown: widget.onTap == null
            ? null
            : (_) => setState(() => _pressed = true),
        onTapUp: widget.onTap == null
            ? null
            : (_) => setState(() => _pressed = false),
        onTapCancel: widget.onTap == null
            ? null
            : () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Lightweight staggered fade + slide entrance for dashboard cards and list items.
class StaggeredFadeSlide extends StatelessWidget {
  final int index;
  final Widget child;
  final Duration duration;

  const StaggeredFadeSlide({
    super.key,
    required this.index,
    required this.child,
    this.duration = const Duration(milliseconds: 280),
  });

  @override
  Widget build(BuildContext context) {
    final clampedDelay = (index.clamp(0, 6)) * 0.08;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: Duration(
        milliseconds: duration.inMilliseconds + (index.clamp(0, 5) * 35),
      ),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final progress =
            ((value - clampedDelay * 0.25) / (1.0 - clampedDelay * 0.25)).clamp(
              0.0,
              1.0,
            );
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, (1.0 - progress) * 14),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// Subtle animated medical pulse emblem used on splash and reminder banners.
class PulsingMedicalEmblem extends StatefulWidget {
  final IconData icon;
  final double size;
  final Color color;
  final Color haloColor;

  const PulsingMedicalEmblem({
    super.key,
    required this.icon,
    this.size = 44,
    this.color = AppTheme.white,
    this.haloColor = AppTheme.lightGreen,
  });

  @override
  State<PulsingMedicalEmblem> createState() => _PulsingMedicalEmblemState();
}

class _PulsingMedicalEmblemState extends State<PulsingMedicalEmblem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final scale = 1.0 + (_controller.value * 0.06);
        final haloOpacity = 0.22 + (_controller.value * 0.16);
        return Transform.scale(
          scale: scale,
          child: Container(
            padding: EdgeInsets.all(widget.size * 0.38),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.haloColor.withValues(alpha: haloOpacity),
            ),
            child: child,
          ),
        );
      },
      child: Icon(widget.icon, size: widget.size, color: widget.color),
    );
  }
}

/// Animated CarePoint loading screen shown while the existing AuthGate resolves.
class CarePointSplashScreen extends StatefulWidget {
  final String subtitle;

  const CarePointSplashScreen({
    super.key,
    this.subtitle = 'Your Health, Our Priority',
  });

  @override
  State<CarePointSplashScreen> createState() => _CarePointSplashScreenState();
}

class _CarePointSplashScreenState extends State<CarePointSplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _glowController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);
  late final AnimationController _rotationController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  )..repeat();

  @override
  void dispose() {
    _glowController.dispose();
    _rotationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppTheme.deepHeroGradient),
        child: SafeArea(
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.88, end: 1.0),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) {
                return Opacity(
                  opacity: ((value - 0.88) / 0.12).clamp(0.0, 1.0),
                  child: Transform.scale(scale: value, child: child),
                );
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _glowController,
                    builder: (context, child) {
                      final pulse = _glowController.value;
                      return Transform.scale(
                        scale: 0.98 + (pulse * 0.035),
                        child: Container(
                          width: 154,
                          height: 154,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.white.withValues(
                                  alpha: 0.08 + (pulse * 0.13),
                                ),
                                blurRadius: 18 + (pulse * 16),
                                spreadRadius: 1 + (pulse * 4),
                              ),
                            ],
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              RotationTransition(
                                turns: _rotationController,
                                child: SizedBox(
                                  width: 148,
                                  height: 148,
                                  child: CircularProgressIndicator(
                                    value: 0.72,
                                    strokeWidth: 1.5,
                                    color: AppTheme.white.withValues(
                                      alpha: 0.32,
                                    ),
                                  ),
                                ),
                              ),
                              const CarePointLogoAsset(
                                size: 112,
                                cornerRadius: 28,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'CarePoint',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.white,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    widget.subtitle,
                    style: TextStyle(
                      color: AppTheme.white.withValues(alpha: 0.86),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 26),
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Animated skeleton placeholder box in subtle healthcare off-white / light green.
class CarePointSkeletonBox extends StatefulWidget {
  final double? width;
  final double height;
  final BorderRadius borderRadius;

  const CarePointSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
  });

  @override
  State<CarePointSkeletonBox> createState() => _CarePointSkeletonBoxState();
}

class _CarePointSkeletonBoxState extends State<CarePointSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final color = Color.lerp(
          AppTheme.lightGreen.withValues(alpha: 0.65),
          AppTheme.borderColor.withValues(alpha: 0.75),
          _controller.value,
        )!;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: widget.borderRadius,
          ),
        );
      },
    );
  }
}

/// Reusable animated list skeleton screen replacing blank spinners while streams load.
class ListCardSkeleton extends StatelessWidget {
  final int count;

  const ListCardSkeleton({super.key, this.count = 4});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView.builder(
          padding: const EdgeInsets.all(20),
          itemCount: count,
          itemBuilder: (context, index) => Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CarePointSkeletonBox(
                        width: 52,
                        height: 52,
                        borderRadius: BorderRadius.all(Radius.circular(26)),
                      ),
                      SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CarePointSkeletonBox(width: 170, height: 16),
                            SizedBox(height: 8),
                            CarePointSkeletonBox(width: 120, height: 12),
                          ],
                        ),
                      ),
                      CarePointSkeletonBox(width: 68, height: 24),
                    ],
                  ),
                  SizedBox(height: 14),
                  CarePointSkeletonBox(height: 12),
                  SizedBox(height: 8),
                  CarePointSkeletonBox(width: 210, height: 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Animated booking confirmation dialog shown after a real Firestore booking succeeds.
class BookingConfirmedDialog extends StatelessWidget {
  final String doctorName;
  final String specialty;
  final String dateLabel;
  final String timeSlot;
  final String feeLabel;

  const BookingConfirmedDialog({
    super.key,
    required this.doctorName,
    required this.specialty,
    required this.dateLabel,
    required this.timeSlot,
    required this.feeLabel,
  });

  static Future<void> show(
    BuildContext context, {
    required String doctorName,
    required String specialty,
    required String dateLabel,
    required String timeSlot,
    required String feeLabel,
  }) {
    return showCarePointDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BookingConfirmedDialog(
        doctorName: doctorName,
        specialty: specialty,
        dateLabel: dateLabel,
        timeSlot: timeSlot,
        feeLabel: feeLabel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.4, end: 1.0),
            duration: const Duration(milliseconds: 380),
            curve: Curves.elasticOut,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppTheme.lightGreen,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: AppTheme.primaryGreen,
                size: 48,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Appointment Requested!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppTheme.darkText,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your slot with $doctorName ($specialty) has been locked and sent for confirmation.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppTheme.mutedText, height: 1.45),
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.offWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$dateLabel • $timeSlot',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.darkText,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Consultation Fee: $feeLabel (Pay at Clinic)',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.primaryGreen,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('View My Bookings'),
          ),
        ),
      ],
    );
  }
}

/// Subtle sync indicator chip reflecting Firestore local cache vs server state.
class SyncStatusChip extends StatelessWidget {
  final bool isFromCache;
  final bool hasPendingWrites;

  const SyncStatusChip({
    super.key,
    required this.isFromCache,
    required this.hasPendingWrites,
  });

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final IconData icon;
    final String label;

    if (hasPendingWrites) {
      bg = AppTheme.warningOrange.withValues(alpha: 0.12);
      fg = AppTheme.warningOrange;
      icon = Icons.sync_rounded;
      label = 'Pending sync';
    } else if (isFromCache) {
      bg = AppTheme.mutedBlue.withValues(alpha: 0.14);
      fg = AppTheme.mutedBlue;
      icon = Icons.cloud_off_rounded;
      label = 'Offline cache';
    } else {
      bg = AppTheme.lightGreen;
      fg = AppTheme.primaryGreen;
      icon = Icons.cloud_done_rounded;
      label = 'Synced';
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Styled floating feedback SnackBars for success, error, and informational notices.
class CarePointFeedback {
  CarePointFeedback._();

  static void showSuccess(BuildContext context, String message) {
    _show(
      context,
      message: message,
      icon: Icons.check_circle_rounded,
      accent: AppTheme.secondaryGreen,
    );
  }

  static void showError(BuildContext context, String message) {
    _show(
      context,
      message: message,
      icon: Icons.error_outline_rounded,
      accent: AppTheme.errorRed,
    );
  }

  static void showInfo(BuildContext context, String message) {
    _show(
      context,
      message: message,
      icon: Icons.info_outline_rounded,
      accent: AppTheme.mutedBlue,
    );
  }

  static void _show(
    BuildContext context, {
    required String message,
    required IconData icon,
    required Color accent,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: accent, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}
