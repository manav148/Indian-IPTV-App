import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class ChannelAvatar extends StatelessWidget {
  final String name;
  final String? logoUrl;
  final double size;
  final double borderRadius;

  const ChannelAvatar({
    super.key,
    required this.name,
    this.logoUrl,
    this.size = 52,
    this.borderRadius = 12,
  });

  static const List<List<Color>> _gradients = [
    [Color(0xFFFF5A36), Color(0xFFE11D48)],
    [Color(0xFF0EA5E9), Color(0xFF2563EB)],
    [Color(0xFF10B981), Color(0xFF059669)],
    [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
    [Color(0xFFF59E0B), Color(0xFFEA580C)],
    [Color(0xFFEC4899), Color(0xFFBE185D)],
    [Color(0xFF14B8A6), Color(0xFF0284C7)],
    [Color(0xFF6366F1), Color(0xFF4338CA)],
  ];

  @override
  Widget build(BuildContext context) {
    final hasLogo = logoUrl != null && logoUrl!.isNotEmpty;
    if (!hasLogo) {
      return _buildMonogram();
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.all(size * 0.12),
      child: Image.network(
        logoUrl!,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _buildMonogram(inContainer: true),
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return _buildMonogram(inContainer: true);
        },
      ),
    );
  }

  Widget _buildMonogram({bool inContainer = false}) {
    final hash = name.codeUnits.fold<int>(0, (acc, c) => (acc * 31 + c) & 0x7fffffff);
    final colors = _gradients[hash % _gradients.length];
    final initials = _extractInitials(name);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(
          inContainer ? (borderRadius - 3).clamp(4, borderRadius) : borderRadius,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  String _extractInitials(String input) {
    final cleaned = input
        .replaceAll(RegExp(r'[^a-zA-Z0-9\s]'), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (cleaned.isEmpty) return 'TV';
    if (cleaned.length == 1) {
      final word = cleaned.first;
      return word.length >= 2
          ? word.substring(0, 2).toUpperCase()
          : word.toUpperCase();
    }
    return '${cleaned[0][0]}${cleaned[1][0]}'.toUpperCase();
  }
}
