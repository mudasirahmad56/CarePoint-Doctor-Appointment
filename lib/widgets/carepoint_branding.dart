import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum CarePointRole {
  patient(
    icon: Icons.person_rounded,
    colors: [AppTheme.primaryBlue, AppTheme.adminPurple],
  ),
  doctor(
    icon: Icons.medical_services_rounded,
    colors: [AppTheme.primaryNavy, AppTheme.primaryBlue, AppTheme.adminPurple],
  ),
  admin(
    icon: Icons.admin_panel_settings_rounded,
    colors: [AppTheme.adminPurple, Color(0xFF1D4ED8)],
  );

  const CarePointRole({required this.icon, required this.colors});

  final IconData icon;
  final List<Color> colors;

  static CarePointRole fromAccountType(String accountType) {
    return switch (accountType) {
      'doctor' => CarePointRole.doctor,
      'admin' => CarePointRole.admin,
      _ => CarePointRole.patient,
    };
  }
}

class CarePointRoleMark extends StatelessWidget {
  final CarePointRole role;
  final double size;
  final double iconSize;

  const CarePointRoleMark({
    super.key,
    required this.role,
    this.size = 56,
    this.iconSize = 29,
  });

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: role.colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(size * 0.29),
          border: Border.all(color: AppTheme.white.withValues(alpha: 0.5)),
          boxShadow: [
            BoxShadow(
              color: role.colors.last.withValues(alpha: 0.2),
              blurRadius: size * 0.28,
              offset: Offset(0, size * 0.08),
            ),
          ],
        ),
        child: Icon(role.icon, color: AppTheme.white, size: iconSize),
      ),
    );
  }
}
