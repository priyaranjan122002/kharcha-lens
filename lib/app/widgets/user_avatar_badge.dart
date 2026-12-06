import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';

/// Circular user avatar badge for KharchaLens.
///
/// Renders the user's base64-encoded photo when [user?.photoBase64] is
/// non-empty (falling back cleanly on decode or image errors). Otherwise,
/// renders a gender-aware default avatar tailored to [user?.gender].
class UserAvatarBadge extends StatelessWidget {
  final AuthUser? user;
  final double size;
  final VoidCallback? onTap;

  static const Color _maleTintColor = Color(0xFF3B76D6);
  static const Color _femaleTintColor = Color(0xFFC75B8A);

  const UserAvatarBadge({
    super.key,
    required this.user,
    this.size = 36,
    this.onTap,
  });

  Uint8List? _decodePhotoBytes(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // Support optional data URI prefix such as "data:image/png;base64,...".
    final commaIndex = trimmed.indexOf(',');
    final payload = trimmed.startsWith('data:') && commaIndex != -1
        ? trimmed.substring(commaIndex + 1)
        : trimmed;

    try {
      final bytes = base64Decode(payload);
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = KharchaColors.of(context);
    final photoBytes = _decodePhotoBytes(user?.photoBase64);

    final Widget content = photoBytes != null
        ? ClipOval(
            child: Image.memory(
              photoBytes,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => _FallbackGenderAvatar(
                gender: user?.gender,
                size: size,
                colors: colors,
              ),
            ),
          )
        : _FallbackGenderAvatar(
            gender: user?.gender,
            size: size,
            colors: colors,
          );

    final Widget framed = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: colors.borderHairline,
          width: 1,
        ),
      ),
      child: content,
    );

    if (onTap == null) return framed;

    return Semantics(
      button: true,
      label: 'Open profile details',
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: framed,
        ),
      ),
    );
  }
}

class _FallbackGenderAvatar extends StatelessWidget {
  final UserGender? gender;
  final double size;
  final KharchaColors colors;

  const _FallbackGenderAvatar({
    required this.gender,
    required this.size,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color bgColor, Color fgColor) = switch (gender) {
      UserGender.male => (
        Icons.face_rounded,
        UserAvatarBadge._maleTintColor.withValues(alpha: 0.14),
        UserAvatarBadge._maleTintColor,
      ),
      UserGender.female => (
        Icons.face_3_rounded,
        UserAvatarBadge._femaleTintColor.withValues(alpha: 0.14),
        UserAvatarBadge._femaleTintColor,
      ),
      UserGender.other || null => (
        Icons.person_rounded,
        colors.brandTint,
        colors.brandPrimary,
      ),
    };

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: size * 0.56,
        color: fgColor,
      ),
    );
  }
}
