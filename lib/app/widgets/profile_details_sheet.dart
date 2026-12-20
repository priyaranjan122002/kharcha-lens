import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';
import 'package:kharcha_lens/app/theme/passbook.dart';
import 'package:kharcha_lens/app/widgets/user_avatar_badge.dart';

/// Modal paper sheet displaying the active KharchaLens user profile and
/// allowing edits to display name, gender-aware default avatar, custom/preset
/// photo, and sign-out.
class ProfileDetailsSheet extends ConsumerStatefulWidget {
  const ProfileDetailsSheet({super.key});

  /// Opens [ProfileDetailsSheet] as a paper modal bottom sheet.
  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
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
    final base64Controller = TextEditingController(text: _photoBase64 ?? '');
    String? dialogError;

    final result = await showDialog<String?>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final dialogColors = KharchaColors.of(context);
            return AlertDialog(
              backgroundColor: dialogColors.surfaceElevated,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(KharchaRadius.heroCard),
                side: BorderSide(color: dialogColors.borderHairline),
              ),
              title: Text(
                'Set photo',
                style: KharchaTypography.titleSection.copyWith(
                  color: dialogColors.textPrimary,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Choose a preset stamp or paste a base64 image string.',
                      style: KharchaTypography.labelMeta.copyWith(
                        color: dialogColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s16),
                    Text(
                      'PRESET STAMPS',
                      style: KharchaTypography.labelCaps.copyWith(
                        color: dialogColors.textTertiary,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s8),
                    Wrap(
                      spacing: KharchaSpacing.s16,
                      runSpacing: KharchaSpacing.s12,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        for (final preset in _presetAvatars(context))
                          _PresetAvatarOption(
                            label: preset.label,
                            color: preset.color,
                            initial: _initialsFor(_nameController.text),
                            onTap: () async {
                              final fgColor =
                                  ThemeData.estimateBrightnessForColor(
                                            preset.color,
                                          ) ==
                                          Brightness.dark
                                      ? Colors.white
                                      : const Color(0xFF111111);
                              final encoded = await _renderMonogramPngBase64(
                                initial: _initialsFor(_nameController.text),
                                backgroundColor: preset.color,
                                foregroundColor: fgColor,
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
                        color: dialogColors.textTertiary,
                      ),
                    ),
                    const SizedBox(height: KharchaSpacing.s8),
                    TextField(
                      controller: base64Controller,
                      maxLines: 3,
                      style: KharchaTypography.labelMeta.copyWith(
                        fontFamily: KharchaTypography.fontMono,
                        color: dialogColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Paste base64 or data:image/png;base64,…',
                        hintStyle: KharchaTypography.labelMeta.copyWith(
                          color: dialogColors.textTertiary,
                        ),
                        filled: true,
                        fillColor: dialogColors.surfacePrimary,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.button),
                          borderSide:
                              BorderSide(color: dialogColors.borderHairline),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.button),
                          borderSide:
                              BorderSide(color: dialogColors.borderHairline),
                        ),
                      ),
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: KharchaSpacing.s8),
                      Text(
                        dialogError!,
                        style: KharchaTypography.labelCaps.copyWith(
                          color: dialogColors.semanticDebitAlert,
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
                      color: dialogColors.textSecondary,
                    ),
                  ),
                ),
                TextButton(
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
                  child: Text(
                    'Apply',
                    style: KharchaTypography.titleCard.copyWith(
                      color: dialogColors.brandPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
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
    required Color foregroundColor,
  }) async {
    const double dim = 96;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    final bgPaint = Paint()..color = backgroundColor;
    canvas.drawRect(const Rect.fromLTWH(0, 0, dim, dim), bgPaint);

    final textPainter = TextPainter(
      text: TextSpan(
        text: initial,
        style: TextStyle(
          color: foregroundColor,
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
      Navigator.of(context).popUntil((route) => route.isFirst);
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
                style: KharchaTypography.displaySerif.copyWith(
                  color: colors.textPrimary,
                  fontSize: 26,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s12),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(
                  'Close',
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.brandPrimary,
                  ),
                ),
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
          KharchaSpacing.s20,
          KharchaSpacing.s8,
          KharchaSpacing.s20,
          KharchaSpacing.s24 + bottomInset,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colors.borderHairline,
                          borderRadius:
                              BorderRadius.circular(KharchaRadius.pill),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        color: colors.textSecondary,
                        size: 20,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: KharchaSpacing.s8),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (user.email != null && user.email!.isNotEmpty) ...[
                          const SizedBox(height: KharchaSpacing.s4),
                          MonoRef(value: user.email!),
                        ],
                        const SizedBox(height: KharchaSpacing.s4),
                        MonoRef(
                          value: 'ID ${user.uid}',
                          color: colors.textTertiary,
                        ),
                        const SizedBox(height: KharchaSpacing.s4),
                        Row(
                          children: [
                            Icon(
                              _providerIcon(user.providerType),
                              size: 12,
                              color: colors.textTertiary,
                            ),
                            const SizedBox(width: KharchaSpacing.s4),
                            Flexible(
                              child: MonoRef(
                                value: _providerLabel(user.providerType)
                                    .toUpperCase(),
                                color: colors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: KharchaSpacing.s12),

              Wrap(
                spacing: KharchaSpacing.s8,
                runSpacing: KharchaSpacing.s4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: _isSaving ? null : _openPhotoPickerDialog,
                    icon: Icon(
                      Icons.photo_camera_outlined,
                      size: 16,
                      color: colors.brandPrimary,
                    ),
                    label: Text(
                      'Upload / set photo',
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
                  if (_photoBase64 != null && _photoBase64!.isNotEmpty)
                    TextButton(
                      onPressed: _isSaving
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              setState(() => _photoBase64 = null);
                            },
                      style: TextButton.styleFrom(
                        foregroundColor: colors.textSecondary,
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: KharchaSpacing.s12,
                        ),
                      ),
                      child: Text(
                        'Clear photo',
                        style: KharchaTypography.labelMeta.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: KharchaSpacing.s12),

              if (_errorMessage != null) ...[
                Text(
                  _errorMessage!,
                  style: KharchaTypography.labelCaps.copyWith(
                    color: colors.semanticDebitAlert,
                  ),
                ),
                const SizedBox(height: KharchaSpacing.s12),
              ],

              Text(
                'DISPLAY NAME',
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.textTertiary,
                ),
              ),
              const SizedBox(height: KharchaSpacing.s8),
              TextField(
                controller: _nameController,
                enabled: !_isSaving,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() {}),
                style: KharchaTypography.bodyDefault.copyWith(
                  color: colors.textPrimary,
                ),
                decoration: _fieldDecoration(colors),
              ),
              const SizedBox(height: KharchaSpacing.s20),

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
                      selected: _selectedGender == UserGender.male,
                      enabled: !_isSaving,
                      onTap: () =>
                          setState(() => _selectedGender = UserGender.male),
                    ),
                  ),
                  const SizedBox(width: KharchaSpacing.s8),
                  Expanded(
                    child: _ProfileGenderChip(
                      label: 'Female',
                      icon: Icons.face_3_rounded,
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
                      selected: _selectedGender == UserGender.other,
                      enabled: !_isSaving,
                      onTap: () =>
                          setState(() => _selectedGender = UserGender.other),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: KharchaSpacing.s24),
              if (user.providerType == AuthProviderType.google &&
                  !user.hasPasswordProvider) ...[
                _GooglePasswordLinkCard(isParentBusy: _isSaving),
                const SizedBox(height: KharchaSpacing.s20),
              ],

              if (_isSaving)
                Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: colors.brandPrimary,
                    borderRadius:
                        BorderRadius.circular(KharchaRadius.button),
                  ),
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.brandOnPrimary,
                    ),
                  ),
                )
              else
                LedgerButton(
                  label: 'Save profile',
                  onTap: () => _saveProfile(user),
                ),
              const SizedBox(height: KharchaSpacing.s12),
              TextButton.icon(
                onPressed: _isSaving ? null : _signOut,
                icon: Icon(
                  Icons.logout_rounded,
                  size: 16,
                  color: colors.semanticDebitAlert,
                ),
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
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(KharchaColors colors) {
    return InputDecoration(
      hintText: 'Your name',
      hintStyle: KharchaTypography.bodyDefault.copyWith(
        color: colors.textTertiary,
      ),
      filled: true,
      fillColor: colors.surfacePrimary,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: KharchaSpacing.s12,
        vertical: KharchaSpacing.s12,
      ),
      prefixIcon: Icon(
        Icons.badge_outlined,
        size: 18,
        color: colors.textTertiary,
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
    );
  }
}

List<({String label, Color color})> _presetAvatars(BuildContext context) {
  final colors = KharchaColors.of(context);
  return [
    (label: 'INK', color: colors.brandPrimary),
    (label: 'MADDER', color: colors.accentMargin),
    (label: 'CREDIT', color: colors.semanticCredit),
    (label: 'ALERT', color: colors.semanticWarning),
  ];
}

class _ProfileGenderChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _ProfileGenderChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Semantics(
      selected: selected,
      button: true,
      enabled: enabled,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  onTap();
                }
              : null,
          borderRadius: BorderRadius.circular(KharchaRadius.squircle),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(
              horizontal: KharchaSpacing.s8,
              vertical: KharchaSpacing.s8,
            ),
            decoration: BoxDecoration(
              color: selected ? colors.brandTint : Colors.transparent,
              borderRadius: BorderRadius.circular(KharchaRadius.squircle),
              border: Border.all(
                color: selected ? colors.brandPrimary : colors.borderHairline,
                width: selected ? 1.2 : 1,
              ),
            ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? colors.brandPrimary : colors.textSecondary,
              ),
              const SizedBox(width: KharchaSpacing.s4),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: KharchaTypography.labelMeta.copyWith(
                    color:
                        selected ? colors.brandPrimary : colors.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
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
    final colors = KharchaColors.of(context);
    final fgColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
            ? Colors.white
            : const Color(0xFF111111);
    return Semantics(
      button: true,
      label: 'Select $label preset avatar',
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(KharchaRadius.squircle),
                border: Border.all(color: colors.borderHairline),
              ),
              alignment: Alignment.center,
              child: Text(
                initial,
                style: KharchaTypography.titleSection.copyWith(
                  color: fgColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: KharchaSpacing.s4),
            Text(
              label,
              style: KharchaTypography.labelCaps.copyWith(
                color: colors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GooglePasswordLinkCard extends ConsumerStatefulWidget {
  final bool isParentBusy;

  const _GooglePasswordLinkCard({required this.isParentBusy});

  @override
  ConsumerState<_GooglePasswordLinkCard> createState() =>
      _GooglePasswordLinkCardState();
}

class _GooglePasswordLinkCardState
    extends ConsumerState<_GooglePasswordLinkCard> {
  final _passwordController = TextEditingController();
  bool _expanded = false;
  bool _obscure = true;
  bool _linking = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitLink() async {
    if (_linking || widget.isParentBusy) return;
    final password = _passwordController.text;
    if (password.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters.');
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _linking = true;
      _error = null;
    });
    try {
      await ref
          .read(authUserProvider.notifier)
          .linkEmailPassword(password: password);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email & password login enabled')),
      );
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not link password. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _linking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    return Container(
      padding: const EdgeInsets.all(KharchaSpacing.s16),
      decoration: BoxDecoration(
        color: colors.surfacePrimary,
        borderRadius: BorderRadius.circular(KharchaRadius.groupedList),
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(colors),
          if (_expanded) ...[
            const SizedBox(height: KharchaSpacing.s12),
            _buildPasswordInput(colors),
            if (_error != null) ...[
              const SizedBox(height: KharchaSpacing.s8),
              Text(
                _error!,
                style: KharchaTypography.labelCaps.copyWith(
                  color: colors.semanticDebitAlert,
                ),
              ),
            ],
            const SizedBox(height: KharchaSpacing.s12),
            _buildActions(colors),
          ],
        ],
      ),
    );
  }

  Widget _buildHeader(KharchaColors colors) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enable Email & Password Login',
                style: KharchaTypography.titleCard.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Set a password to also sign in with your email.',
                style: KharchaTypography.labelMeta.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (!_expanded)
          TextButton(
            onPressed: widget.isParentBusy
                ? null
                : () => setState(() => _expanded = true),
            style: TextButton.styleFrom(
              foregroundColor: colors.brandPrimary,
              minimumSize: const Size(48, 48),
            ),
            child: const Text('Set password'),
          ),
      ],
    );
  }

  Widget _buildPasswordInput(KharchaColors colors) {
    return TextField(
      controller: _passwordController,
      enabled: !_linking && !widget.isParentBusy,
      obscureText: _obscure,
      style: KharchaTypography.bodyDefault.copyWith(color: colors.textPrimary),
      decoration: InputDecoration(
        labelText: 'Password',
        hintText: 'At least 6 characters',
        filled: true,
        fillColor: colors.surfaceSubtle.withValues(alpha: 0.45),
        isDense: true,
        suffixIcon: IconButton(
          tooltip: _obscure ? 'Show password' : 'Hide password',
          onPressed: () => setState(() => _obscure = !_obscure),
          icon: Icon(
            _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            size: 18,
            color: colors.textSecondary,
          ),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.borderHairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colors.borderHairline),
        ),
      ),
    );
  }

  Widget _buildActions(KharchaColors colors) {
    return Row(
      children: [
        TextButton(
          onPressed: _linking
              ? null
              : () => setState(() {
                    _expanded = false;
                    _error = null;
                    _passwordController.clear();
                  }),
          style: TextButton.styleFrom(
            foregroundColor: colors.textSecondary,
            minimumSize: const Size(48, 48),
          ),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: KharchaSpacing.s8),
        Expanded(
          child: FilledButton(
            onPressed: _linking || widget.isParentBusy ? null : _submitLink,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: colors.brandPrimary,
              foregroundColor: colors.brandOnPrimary,
              shape: const StadiumBorder(),
            ),
            child: Text(_linking ? 'Linking…' : 'Link Password'),
          ),
        ),
      ],
    );
  }
}
