import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../auth_screen.dart';
import '../models/doctor.dart';
import '../services/profile_image_service.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/phone_launcher.dart';
import 'carepoint_animations.dart';

/// Marks subtrees hosted inside root [AuthGate] so sign-out resets to root cleanly.
class AuthGateScope extends InheritedWidget {
  const AuthGateScope({super.key, required super.child});

  static bool of(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AuthGateScope>() != null;
  }

  @override
  bool updateShouldNotify(covariant AuthGateScope oldWidget) => false;
}

/// Shared confirmed sign-out helper that clears state and resets navigation.
class AuthSignOutHelper {
  AuthSignOutHelper._();

  static Future<void> confirmAndSignOut(
    BuildContext context, {
    VoidCallback? onClearState,
    Future<void> Function()? signOut,
    WidgetBuilder? fallbackDestinationBuilder,
  }) async {
    final confirm = await showCarePointDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'Are you sure you want to sign out of your CarePoint account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.errorRed),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    if (confirm != true || !context.mounted) return;
    await signOutAndReset(
      context,
      onClearState: onClearState,
      signOut: signOut,
      fallbackDestinationBuilder: fallbackDestinationBuilder,
    );
  }

  static Future<void> signOutAndReset(
    BuildContext context, {
    VoidCallback? onClearState,
    Future<void> Function()? signOut,
    WidgetBuilder? fallbackDestinationBuilder,
  }) async {
    try {
      onClearState?.call();
      await (signOut ?? () => FirebaseAuth.instance.signOut())();
      if (!context.mounted) return;

      final navigator = Navigator.of(context, rootNavigator: true);
      if (AuthGateScope.of(context)) {
        navigator.popUntil((route) => route.isFirst);
      } else {
        await navigator.pushAndRemoveUntil(
          CarePointPageRoute(
            builder:
                fallbackDestinationBuilder ??
                (_) => const RoleSelectionScreen(),
          ),
          (route) => false,
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Unable to sign out: $e')));
    }
  }
}

/// Semantic status pill used across Patient, Doctor, and Admin views.
class StatusBadge extends StatelessWidget {
  final String status;

  const StatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 11,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Displays either the formatted consultation fee or a clickable "Contact Clinic" chip.
class ConsultationFeePill extends StatelessWidget {
  final String rawFee;
  final String? clinicPhone;
  final String clinicName;
  final bool compact;

  const ConsultationFeePill({
    super.key,
    required this.rawFee,
    required this.clinicPhone,
    required this.clinicName,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasFee = FeeHelper.hasValidFee(rawFee);
    final label = FeeHelper.formatFee(rawFee);

    if (hasFee) {
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 5 : 7,
        ),
        decoration: BoxDecoration(
          color: AppTheme.lightGreen,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: AppTheme.primaryGreen,
            fontWeight: FontWeight.bold,
            fontSize: compact ? 12 : 13,
          ),
        ),
      );
    }

    return InkWell(
      onTap: () => ContactDialer.callClinic(
        context,
        phoneNumber: clinicPhone,
        clinicOrDoctorName: clinicName,
      ),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 5 : 7,
        ),
        decoration: BoxDecoration(
          color: AppTheme.lightGreen.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: AppTheme.primaryGreen.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.phone_outlined,
              size: compact ? 13 : 15,
              color: AppTheme.primaryGreen,
            ),
            const SizedBox(width: 5),
            Text(
              'Contact Clinic',
              style: TextStyle(
                color: AppTheme.primaryGreen,
                fontWeight: FontWeight.w600,
                fontSize: compact ? 12 : 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reusable avatar widget displaying device-local image bytes or initials.
class UserAvatar extends StatefulWidget {
  final String initials;
  final Uint8List? localBytes;
  final String? localUid;
  final ProfileImageService? imageService;
  final double radius;
  final Color backgroundColor;
  final Color foregroundColor;
  final double fontSize;

  const UserAvatar({
    super.key,
    required this.initials,
    this.localBytes,
    this.localUid,
    this.imageService,
    this.radius = 28,
    this.backgroundColor = AppTheme.lightGreen,
    this.foregroundColor = AppTheme.primaryGreen,
    this.fontSize = 16,
  });

  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  late final ProfileImageService _imageService =
      widget.imageService ?? ProfileImageService();
  Uint8List? _loadedLocalBytes;

  @override
  void initState() {
    super.initState();
    ProfileImageService.revisionNotifier.addListener(_onRevisionChanged);
    _refreshLocalImage();
  }

  @override
  void didUpdateWidget(covariant UserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.localUid != oldWidget.localUid ||
        widget.localBytes != oldWidget.localBytes) {
      _refreshLocalImage();
    }
  }

  @override
  void dispose() {
    ProfileImageService.revisionNotifier.removeListener(_onRevisionChanged);
    super.dispose();
  }

  void _onRevisionChanged() {
    _refreshLocalImage();
  }

  Future<void> _refreshLocalImage() async {
    if (widget.localBytes != null) {
      if (mounted && _loadedLocalBytes != widget.localBytes) {
        setState(() => _loadedLocalBytes = widget.localBytes);
      }
      return;
    }

    final uid = widget.localUid?.trim() ?? '';
    if (uid.isEmpty) {
      if (mounted && _loadedLocalBytes != null) {
        setState(() => _loadedLocalBytes = null);
      }
      return;
    }

    final cached = _imageService.getCachedBytes(uid);
    if (cached != null && mounted) {
      setState(() => _loadedLocalBytes = cached);
    }

    final loaded = await _imageService.loadLocalProfileImage(uid);
    if (!mounted) return;
    if (loaded != _loadedLocalBytes) {
      setState(() => _loadedLocalBytes = loaded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = widget.localBytes ?? _loadedLocalBytes;
    final ImageProvider? foreground = (bytes != null && bytes.isNotEmpty)
        ? MemoryImage(bytes)
        : null;

    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: widget.backgroundColor,
      foregroundImage: foreground,
      onForegroundImageError: foreground != null
          ? (_, _) {
              if (bytes != null && mounted) {
                setState(() => _loadedLocalBytes = null);
              }
            }
          : null,
      child: Text(
        widget.initials,
        style: TextStyle(
          color: widget.foregroundColor,
          fontWeight: FontWeight.bold,
          fontSize: widget.fontSize,
        ),
      ),
    );
  }
}

/// Reusable Doctor Card displaying specialty, hospital/city, rating, fee, and Contact Clinic.
class DoctorCard extends StatelessWidget {
  final Doctor doctor;
  final VoidCallback? onTap;

  const DoctorCard({super.key, required this.doctor, this.onTap});

  @override
  Widget build(BuildContext context) {
    final locationParts = [
      if (doctor.hospital.isNotEmpty) doctor.hospital,
      if (doctor.city.isNotEmpty) doctor.city,
    ].join(', ');

    final content = Padding(
      padding: const EdgeInsets.all(15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(
            initials: doctor.initials,
            localUid: doctor.id,
            radius: 28,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        doctor.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15.5,
                          color: AppTheme.darkText,
                        ),
                      ),
                    ),
                    if (onTap != null)
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: AppTheme.mutedText,
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  doctor.specialty,
                  style: const TextStyle(
                    color: AppTheme.primaryGreen,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if (locationParts.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(
                        Icons.local_hospital_outlined,
                        size: 14,
                        color: AppTheme.mutedText,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          locationParts,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.mutedText,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: AppTheme.starAmber,
                          size: 16,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${doctor.rating} • ${doctor.experience}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.mutedText,
                          ),
                        ),
                      ],
                    ),
                    ConsultationFeePill(
                      rawFee: doctor.rawFee,
                      clinicPhone: doctor.clinicPhone,
                      clinicName: doctor.hospital.isNotEmpty
                          ? doctor.hospital
                          : doctor.name,
                      compact: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return AnimatedScaleTap(
      onTap: onTap,
      child: Card(
        margin: const EdgeInsets.only(bottom: 13),
        child: onTap != null
            ? InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(20),
                child: content,
              )
            : content,
      ),
    );
  }
}

/// Shared profile menu option tile used across Patient, Doctor, and Admin profiles.
class ProfileOptionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const ProfileOptionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScaleTap(
      onTap: onTap,
      child: Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          leading: Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppTheme.lightGreen,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppTheme.primaryGreen, size: 21),
          ),
          title: Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: AppTheme.darkText,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
          ),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: AppTheme.mutedText,
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}

/// Shared confirmed logout card used in Patient, Doctor, and Admin profile views.
class LogoutCard extends StatelessWidget {
  final VoidCallback onTap;

  const LogoutCard({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.errorRed.withValues(alpha: 0.25)),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: AppTheme.errorRed.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.logout_rounded,
            color: AppTheme.errorRed,
            size: 21,
          ),
        ),
        title: const Text(
          'Logout',
          style: TextStyle(
            color: AppTheme.errorRed,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: const Text(
          'Sign out of your CarePoint account',
          style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          size: 20,
          color: AppTheme.errorRed,
        ),
        onTap: onTap,
      ),
    );
  }
}

/// Standard empty-state card used across dashboards and lists.
class EmptyStateCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const EmptyStateCard({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 54,
              color: AppTheme.primaryGreen.withValues(alpha: 0.72),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 17,
                color: AppTheme.darkText,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.mutedText, height: 1.4),
            ),
            if (action case final actionWidget?) ...[
              const SizedBox(height: 16),
              actionWidget,
            ],
          ],
        ),
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Widget? trailing;

  const InfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppTheme.primaryGreen),
          const SizedBox(width: 10),
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: const TextStyle(
                color: AppTheme.mutedText,
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppTheme.darkText,
                fontWeight: FontWeight.w500,
                fontSize: 13.5,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
