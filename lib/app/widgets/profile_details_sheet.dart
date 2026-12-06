import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/widgets/user_avatar_badge.dart';

/// Modal bottom sheet displaying the active KharchaLens user profile and
/// allowing edits to display name, gender-aware default avatar, custom/preset
/// photo, and sign-out.
class ProfileDetailsSheet extends ConsumerStatefulWidget {
  const ProfileDetailsSheet({super.key});

  /// Opens [ProfileDetailsSheet] as a `24dp` top-radius `surfaceElevated`
  /// modal bottom sheet.
  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const ProfileDetailsSheet(),
    );
  }

  @override
  ConsumerState<ProfileDetailsSheet> createState() =>
      _ProfileDetailsSheetState();
}

class _ProfileDetailsSheetState extends ConsumerState<ProfileDetailsSheet> {
  late final TextEditingController _nameController;
  late UserGender _selectedGender;
  String? _photoBase64;
  bool _initialized = false;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authUserProvider);
    _nameController = TextEditingController(text: user?.displayName ?? '');
    _selectedGender = user?.gender ?? UserGender.other;
    _photoBase64 = user?.photoBase64;
    _initialized = true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _providerLabel(AuthProviderType type) {
    return switch (type) {
      AuthProviderType.google => 'Google Account',
      AuthProviderType.email => 'Email Account',
      AuthProviderType.guest => 'Offline Guest',
    };
  }

  IconData _providerIcon(AuthProviderType type) {
    return switch (type) {
      AuthProviderType.google => Icons.verified_user_outlined,
      AuthProviderType.email => Icons.mail_outline_rounded,
      AuthProviderType.guest => Icons.offline_bolt_outlined,
    };
  }

  Future<void> _openPhotoPickerDialog() async {
    final colors = KharchaColors.of(context);
    final base64Controller = TextEditingController(text: _photoBase64 ?? '');
    String? dialogError;

    final result = await showDialog<String?>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: colors.surfaceElevated,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
              ),
              title: Text(
                'Upload / Set Photo',
                style: KharchaTypography.titleSection.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Choose a crisp preset monogram or paste a base64 image string.',
                      style: KharchaTypography.bodyDefault.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s16),
                    Text(
                      'PRESET AVATARS',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final preset in _presetAvatars)
                          _PresetAvatarOption(
                            label: preset.label,
                            color: preset.color,
                            initial: _initialsFor(_nameController.text),
                            onTap: () async {
                              final encoded = await _renderMonogramPngBase64(
                                initial: _initialsFor(_nameController.text),
                                backgroundColor: preset.color,
                              );
                              if (!dialogContext.mounted) return;
                              Navigator.of(dialogContext).pop(encoded);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: KharchaSpacing.s16),
                    Text(
                      'OR PASTE BASE64 IMAGE',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s8),
                    TextField(
                      controller: base64Controller,
                      maxLines: 3,
                      style: KharchaTypography.labelMeta.copyWith(
                        color: colors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Paste base64 or data:image/png;base64,...',
                        hintStyle: KharchaTypography.labelMeta.copyWith(
                          color: colors.textTertiary,
                        ),
                        filled: true,
                        fillColor: colors.surfaceSubtle,
                        border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.button),
                          borderSide: BorderSide(color: colors.borderHairline),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.button),
                          borderSide: BorderSide(color: colors.borderHairline),
                        ),
                      ),
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: KharchaSpacing.s8),
                      Text(
                        dialogError!,
                        style: KharchaTypography.labelMeta.copyWith(
                          color: colors.semanticDebitAlert,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(null),
                  child: Text(
                    'Cancel',
                    style: KharchaTypography.labelMeta.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                FilledButton(
                  onPressed: () {
                    final raw = base64Controller.text.trim();
                    if (raw.isEmpty) {
                      Navigator.of(dialogContext).pop('');
                      return;
                    }
                    final commaIndex = raw.indexOf(',');
                    final payload = raw.startsWith('data:') && commaIndex != -1
                        ? raw.substring(commaIndex + 1)
                        : raw;
                    try {
                      final decoded = base64Decode(payload);
                      if (decoded.isEmpty) {
                        setDialogState(
                          () => dialogError = 'Image data is empty.',
                        );
                        return;
                      }
                      Navigator.of(dialogContext).pop(payload);
                    } catch (_) {
                      setDialogState(
                        () => dialogError = 'Invalid base64 image string.',
                      );
                    }
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.brandPrimary,
                    foregroundColor: colors.brandOnPrimary,
                  ),
                  child: const Text('Apply'),
                ),
              ],
            );
          },
        );
      },
    );

    base64Controller.dispose();
    if (!mounted || result == null) return;
    setState(() {
      _photoBase64 = result.isEmpty ? null : result;
      _errorMessage = null;
    });
  }

  String _initialsFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'K';
    return trimmed.characters.first.toUpperCase();
  }

  Future<String> _renderMonogramPngBase64({
    required String initial,
    required Color backgroundColor,
  }) async {
    const double dim = 96;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final bgPaint = Paint()..color = backgroundColor;
    canvas.drawRect(const Rect.fromLTWH(0, 0, dim, dim), bgPaint);

    final textPainter = TextPainter(
      text: TextSpan(
        text: initial,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 44,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    textPainter.paint(
      canvas,
      Offset(
        (dim - textPainter.width) / 2,
        (dim - textPainter.height) / 2,
      ),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(dim.toInt(), dim.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();
    return base64Encode(bytes);
  }

  Future<void> _saveProfile(AuthUser currentUser) async {
    if (_isSaving) return;
    final trimmedName = _nameController.text.trim();
    if (trimmedName.isEmpty) {
      setState(() => _errorMessage = 'Display name cannot be empty.');
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final updated = currentUser.copyWith(
        displayName: trimmedName,
        gender: _selectedGender,
        photoBase64: _photoBase64,
        clearPhotoBase64: _photoBase64 == null,
      );
      await ref.read(authUserProvider.notifier).updateProfile(updated);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated')),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage = 'Could not save profile changes. Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _signOut() async {
    if (_isSaving) return;
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);
    try {
      await ref.read(authUserProvider.notifier).signOut();
      if (!mounted) return;
      Navigator.of(context).pop();
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildSheetContainer(KharchaColors colors, Widget child) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(KharchaRadius.bottomSheet),
        ),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final user = ref.watch(authUserProvider);

    if (!_initialized && user != null) {
      _nameController.text = user.displayName;
      _selectedGender = user.gender;
      _photoBase64 = user.photoBase64;
      _initialized = true;
    }

    if (user == null) {
      return _buildSheetContainer(
        colors,
        Padding(
          padding: const EdgeInsets.all(KharchaSpacing.s24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'No active profile',
                style: KharchaTypography.titleSection.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s12),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      );
    }

    final previewUser = user.copyWith(
      displayName: _nameController.text.trim().isEmpty
          ? user.displayName
          : _nameController.text.trim(),
      gender: _selectedGender,
      photoBase64: _photoBase64,
      clearPhotoBase64: _photoBase64 == null,
    );

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return _buildSheetContainer(
      colors,
      Padding(
        padding: EdgeInsets.fromLTRB(
          KharchaSpacing.s24,
          KharchaSpacing.s12,
          KharchaSpacing.s24,
          KharchaSpacing.s24 + bottomInset,
        ),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.borderHairline,
                  borderRadius: BorderRadius.circular(KharchaRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s20),

            // Header: 64dp UserAvatarBadge + Name + Email + Provider pill
            Row(
              children: [
                UserAvatarBadge(
                  user: previewUser,
                  size: 64,
                  onTap: _openPhotoPickerDialog,
                ),
                const SizedBox(width: KharchaSpacing.s16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        previewUser.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KharchaTypography.titleSection.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      if (user.email != null && user.email!.isNotEmpty) ...[
                        const SizedBox(height: KharchaSpacing.s4),
                        Text(
                          user.email!,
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
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _providerIcon(user.providerType),
                              size: 13,
                              color: colors.brandPrimary,
                            ),
                            const SizedBox(width: KharchaSpacing.s4),
                            Text(
                              _providerLabel(user.providerType),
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
            const SizedBox(height: KharchaSpacing.s16),

            // Photo action row: Upload / Set Photo + optional Clear Photo
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSaving ? null : _openPhotoPickerDialog,
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: const Text('Upload / Set Photo'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.textPrimary,
                      side: BorderSide(color: colors.borderHairline),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(KharchaRadius.button),
                      ),
                      padding: const EdgeInsets.symmetric(
                        vertical: KharchaSpacing.s12,
                      ),
                    ),
                  ),
                ),
                if (_photoBase64 != null && _photoBase64!.isNotEmpty) ...[
                  const SizedBox(width: KharchaSpacing.s8),
                  TextButton(
                    onPressed: _isSaving
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            setState(() => _photoBase64 = null);
                          },
                    style: TextButton.styleFrom(
                      foregroundColor: colors.textSecondary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: KharchaSpacing.s12,
                        vertical: KharchaSpacing.s12,
                      ),
                    ),
                    child: const Text('Clear Photo'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: KharchaSpacing.s16),

            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(KharchaSpacing.s12),
                decoration: BoxDecoration(
                  color: colors.semanticDebitAlert.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(KharchaRadius.squircle),
                ),
                child: Text(
                  _errorMessage!,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: colors.semanticDebitAlert,
                  ),
                ),
              ),
              const SizedBox(height: KharchaSpacing.s12),
            ],

            // Edit Name field
            TextField(
              controller: _nameController,
              enabled: !_isSaving,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              style: KharchaTypography.bodyDefault.copyWith(
                color: colors.textPrimary,
              ),
              decoration: InputDecoration(
                labelText: 'Display Name',
                labelStyle: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                ),
                filled: true,
                fillColor: colors.surfaceSubtle,
                prefixIcon: Icon(
                  Icons.badge_outlined,
                  size: 20,
                  color: colors.textSecondary,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(KharchaRadius.button),
                  borderSide: BorderSide(color: colors.borderHairline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(KharchaRadius.button),
                  borderSide: BorderSide(color: colors.borderHairline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(KharchaRadius.button),
                  borderSide: BorderSide(color: colors.borderFocus, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Gender selector
            Text(
              'AVATAR GENDER',
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
              ),
            ),
            const SizedBox(height: KharchaSpacing.s8),
            Row(
              children: [
                Expanded(
                  child: _ProfileGenderChip(
                    label: 'Male',
                    icon: Icons.face_rounded,
                    accentColor: const Color(0xFF3B76D6),
                    selected: _selectedGender == UserGender.male,
                    enabled: !_isSaving,
                    onTap: () => setState(() => _selectedGender = UserGender.male),
                  ),
                ),
                const SizedBox(width: KharchaSpacing.s8),
                Expanded(
                  child: _ProfileGenderChip(
                    label: 'Female',
                    icon: Icons.face_3_rounded,
                    accentColor: const Color(0xFFC75B8A),
                    selected: _selectedGender == UserGender.female,
                    enabled: !_isSaving,
                    onTap: () =>
                        setState(() => _selectedGender = UserGender.female),
                  ),
                ),
                const SizedBox(width: KharchaSpacing.s8),
                Expanded(
                  child: _ProfileGenderChip(
                    label: 'Other',
                    icon: Icons.person_rounded,
                    accentColor: colors.brandPrimary,
                    selected: _selectedGender == UserGender.other,
                    enabled: !_isSaving,
                    onTap: () =>
                        setState(() => _selectedGender = UserGender.other),
                  ),
                ),
              ],
            ),
            const SizedBox(height: KharchaSpacing.s20),

            // Save Profile CTA
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: _isSaving ? null : () => _saveProfile(user),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.brandPrimary,
                  foregroundColor: colors.brandOnPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(KharchaRadius.button),
                  ),
                  textStyle: KharchaTypography.titleCard,
                ),
                child: _isSaving
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: colors.brandOnPrimary,
                        ),
                      )
                    : const Text('Save Profile'),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s16),

            // Hairline divider + Sign Out
            Divider(color: colors.borderHairline, height: 1, thickness: 1),
            const SizedBox(height: KharchaSpacing.s8),
            TextButton.icon(
              onPressed: _isSaving ? null : _signOut,
              icon: Icon(
                Icons.logout_rounded,
                size: 18,
                color: colors.semanticDebitAlert,
              ),
              label: Text(
                'Sign Out',
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.semanticDebitAlert,
                ),
              ),
              style: TextButton.styleFrom(
                foregroundColor: colors.semanticDebitAlert,
                padding: const EdgeInsets.symmetric(
                  vertical: KharchaSpacing.s12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(KharchaRadius.button),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _ProfileGenderChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color accentColor;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _ProfileGenderChip({
    required this.label,
    required this.icon,
    required this.accentColor,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onTap();
              }
            : null,
        borderRadius: BorderRadius.circular(KharchaRadius.pill),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(
            horizontal: KharchaSpacing.s8,
            vertical: KharchaSpacing.s8,
          ),
          decoration: BoxDecoration(
            color: selected
                ? accentColor.withValues(alpha: 0.14)
                : colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(KharchaRadius.pill),
            border: Border.all(
              color: selected ? accentColor : colors.borderHairline,
              width: selected ? 1.2 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? accentColor : colors.textSecondary,
              ),
              const SizedBox(width: KharchaSpacing.s4),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.labelMeta.copyWith(
                    color: selected ? accentColor : colors.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresetAvatarOption extends StatelessWidget {
  final String label;
  final Color color;
  final String initial;
  final VoidCallback onTap;

  const _PresetAvatarOption({
    required this.label,
    required this.color,
    required this.initial,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              initial,
              style: KharchaTypography.titleSection.copyWith(
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: KharchaSpacing.s4),
          Text(
            label,
            style: KharchaTypography.labelCaps.copyWith(
              color: KharchaColors.of(context).textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

const _presetAvatars = <({String label, Color color})>[
  (label: 'Emerald', color: Color(0xFF0F6B50)),
  (label: 'Cobalt', color: Color(0xFF3B76D6)),
  (label: 'Rose', color: Color(0xFFC75B8A)),
  (label: 'Amber', color: Color(0xFFB45309)),
];
