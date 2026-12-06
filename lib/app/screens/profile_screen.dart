import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../services/auth_service.dart';
import '../theme/kharchalens_theme.dart';
import '../widgets/profile_details_sheet.dart';
import '../widgets/user_avatar_badge.dart';
import 'settings_screen.dart';

/// Unified Profile & Settings tab for KharchaLens.
///
/// Displays the active user's avatar, display name, email, auth provider pill,
/// edit profile & sign-out actions, followed by all local settings sections.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KharchaColors.of(context);
    final authUser = ref.watch(authUserProvider);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      appBar: AppBar(
        title: const Text('Profile'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          KharchaSpacing.s16,
          KharchaSpacing.s8,
          KharchaSpacing.s16,
          KharchaSpacing.s48,
        ),
        children: [
          _ProfileHeaderCard(
            user: authUser,
            onEditProfile: authUser == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    ProfileDetailsSheet.show(context);
                  },
            onSignOut: authUser == null
                ? null
                : () async {
                    HapticFeedback.mediumImpact();
                    await ref.read(authUserProvider.notifier).signOut();
                  },
          ),
          const SizedBox(height: KharchaSpacing.s24),
          const SettingsSectionsContent(),
        ],
      ),
    );
  }
}

class _ProfileHeaderCard extends StatelessWidget {
  final AuthUser? user;
  final VoidCallback? onEditProfile;
  final VoidCallback? onSignOut;

  const _ProfileHeaderCard({
    required this.user,
    required this.onEditProfile,
    required this.onSignOut,
  });

  String _providerLabel(AuthProviderType? type) {
    return switch (type) {
      AuthProviderType.google => 'Google Account',
      AuthProviderType.email => 'Email Account',
      AuthProviderType.guest || null => 'Offline Guest',
    };
  }

  IconData _providerIcon(AuthProviderType? type) {
    return switch (type) {
      AuthProviderType.google => Icons.verified_user_outlined,
      AuthProviderType.email => Icons.mail_outline_rounded,
      AuthProviderType.guest || null => Icons.offline_bolt_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final displayName = user?.displayName.trim().isNotEmpty == true
        ? user!.displayName.trim()
        : 'Offline Guest';
    final email = user?.email?.trim();

    return Container(
      decoration: KharchaTheme.cardDecoration(
        context,
        radius: KharchaRadius.groupedList,
      ),
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              UserAvatarBadge(
                user: user,
                size: 64,
                onTap: onEditProfile,
              ),
              const SizedBox(width: KharchaSpacing.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KharchaTypography.titleSection.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    if (email != null && email.isNotEmpty) ...[
                      const SizedBox(height: KharchaSpacing.s4),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KharchaTypography.bodyDefault.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: KharchaSpacing.s8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: KharchaSpacing.s12,
                        vertical: KharchaSpacing.s4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.brandTint,
                        borderRadius: BorderRadius.circular(KharchaRadius.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _providerIcon(user?.providerType),
                            size: 13,
                            color: colors.brandPrimary,
                          ),
                          const SizedBox(width: KharchaSpacing.s4),
                          Text(
                            _providerLabel(user?.providerType),
                            style: KharchaTypography.labelMeta.copyWith(
                              color: colors.brandPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (onEditProfile != null || onSignOut != null) ...[
            const SizedBox(height: KharchaSpacing.s16),
            Divider(
              height: 1,
              thickness: 1,
              color: colors.borderHairline,
            ),
            const SizedBox(height: KharchaSpacing.s12),
            Row(
              children: [
                if (onEditProfile != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onEditProfile,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit Profile'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.textPrimary,
                        side: BorderSide(color: colors.borderHairline),
                        shape: RoundedRectangleBorder(
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.button),
                        ),
                      ),
                    ),
                  ),
                if (onEditProfile != null && onSignOut != null)
                  const SizedBox(width: KharchaSpacing.s12),
                if (onSignOut != null)
                  OutlinedButton.icon(
                    onPressed: onSignOut,
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Sign Out'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.semanticDebitAlert,
                      side: BorderSide(
                        color: colors.semanticDebitAlert.withValues(alpha: 0.35),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(KharchaRadius.button),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
