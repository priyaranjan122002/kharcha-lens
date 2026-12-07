import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../services/auth_service.dart';
import '../theme/kharchalens_theme.dart';
import '../theme/passbook.dart';
import '../widgets/profile_details_sheet.dart';
import '../widgets/user_avatar_badge.dart';
import 'settings_screen.dart';

/// Unified Profile & Settings tab for KharchaLens.
///
/// Shows the identity stamp — avatar, name, mono account refs — above the
/// paper settings sections, and a plain-text sign-out at the foot of the page.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = KharchaColors.of(context);
    final authUser = ref.watch(authUserProvider);

    return Scaffold(
      backgroundColor: colors.bgCanvas,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            0,
            0,
            0,
            KharchaSpacing.s32 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            const PassbookHeader(eyebrow: 'PROFILE', title: 'You'),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s16,
              ),
              child: _ProfileIdentity(
                user: authUser,
                onEditProfile: authUser == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        ProfileDetailsSheet.show(context);
                      },
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),
            const Padding(
              padding: EdgeInsets.symmetric(
                horizontal: KharchaSpacing.s16,
              ),
              child: SettingsSectionsContent(),
            ),
            if (authUser != null) ...[
              const SizedBox(height: KharchaSpacing.s16),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s16,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      HapticFeedback.mediumImpact();
                      await ref.read(authUserProvider.notifier).signOut();
                    },
                    icon: const Icon(Icons.logout_rounded, size: 16),
                    label: Text(
                      'Sign out',
                      style: KharchaTypography.titleCard.copyWith(
                        color: colors.semanticDebitAlert,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.semanticDebitAlert,
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: KharchaSpacing.s8,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProfileIdentity extends StatelessWidget {
  final AuthUser? user;
  final VoidCallback? onEditProfile;

  const _ProfileIdentity({
    required this.user,
    required this.onEditProfile,
  });

  String _providerLabel(AuthProviderType? type) {
    return switch (type) {
      AuthProviderType.google => 'Google Account',
      AuthProviderType.email => 'Email Account',
      AuthProviderType.guest || null => 'Offline Guest',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final displayName = user?.displayName.trim().isNotEmpty == true
        ? user!.displayName.trim()
        : 'Offline Guest';
    final email = user?.email?.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: KharchaSpacing.s4),
                  if (email != null && email.isNotEmpty)
                    MonoRef(value: email)
                  else
                    MonoRef(
                      value: _providerLabel(user?.providerType).toUpperCase(),
                    ),
                  const SizedBox(height: KharchaSpacing.s4),
                  MonoRef(
                    value: 'ID ${user?.uid ?? 'LOCAL'}',
                    color: colors.textTertiary,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (onEditProfile != null) ...[
          const SizedBox(height: KharchaSpacing.s8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onEditProfile,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: Text(
                'Edit profile',
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.brandPrimary,
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: colors.brandPrimary,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: KharchaSpacing.s8,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
