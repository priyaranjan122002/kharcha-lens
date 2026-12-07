import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/category_palette.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';

/// Square "stamp" avatar badge for KharchaLens.
///
/// Renders the user's base64-encoded photo when [user?.photoBase64] is
/// non-empty (falling back cleanly on decode or image errors). Otherwise,
/// renders a flat tinted initial or a gender-aware glyph, framed by a single
/// hairline ring. No gradients, no shadows.
class UserAvatarBadge extends StatelessWidget {
  final AuthUser? user;
  final double size;
  final VoidCallback? onTap;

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
    final radius = BorderRadius.circular(KharchaRadius.squircle);

    final Widget content = photoBytes != null
        ? ClipRRect(
            borderRadius: radius,
            child: Image.memory(
              photoBytes,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) => _FallbackAvatar(
                user: user,
                size: size,
                colors: colors,
              ),
            ),
          )
        : _FallbackAvatar(
            user: user,
            size: size,
            colors: colors,
          );

    final Widget framed = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: colors.borderHairline, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: content,
    );

    if (onTap == null) return framed;

    return Semantics(
      button: true,
      label: 'Open profile details',
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: framed,
        ),
      ),
    );
  }
}

class _FallbackAvatar extends StatelessWidget {
  final AuthUser? user;
  final double size;
  final KharchaColors colors;

  const _FallbackAvatar({
    required this.user,
    required this.size,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color tint) = switch (user?.gender) {
      UserGender.male => (
        Icons.face_rounded,
        CategoryPalette.transportAndFuel.color(context),
      ),
      UserGender.female => (
        Icons.face_3_rounded,
        CategoryPalette.shoppingAndLifestyle.color(context),
      ),
      UserGender.other || null => (Icons.person_rounded, colors.brandPrimary),
    };

    final displayName = user?.displayName.trim() ?? '';
    final initial =
        displayName.isEmpty ? null : displayName.characters.first.toUpperCase();

    return Container(
      width: size,
      height: size,
      color: tint.withValues(alpha: 0.12),
      alignment: Alignment.center,
      child: initial != null
          ? Text(
              initial,
              style: KharchaTypography.titleSection.copyWith(
                color: tint,
                fontSize: size * 0.42,
                height: 1,
              ),
            )
          : Icon(
              icon,
              size: size * 0.52,
              color: tint,
            ),
    );
  }
}
