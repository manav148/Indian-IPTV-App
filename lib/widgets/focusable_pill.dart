import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A pill button with clear visual focus feedback for Android TV D-pad remotes
/// as well as responsive touch feedback on mobile.
class FocusablePill extends StatefulWidget {
  final String label;
  final IconData? icon;
  final String? badge;
  final bool selected;
  final VoidCallback onPressed;
  final Color activeColor;
  final bool autofocus;

  const FocusablePill({
    super.key,
    required this.label,
    this.icon,
    this.badge,
    required this.selected,
    required this.onPressed,
    this.activeColor = AppColors.accent,
    this.autofocus = false,
  });

  @override
  State<FocusablePill> createState() => _FocusablePillState();
}

class _FocusablePillState extends State<FocusablePill> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final borderColor = _isFocused
        ? AppColors.cyan
        : widget.selected
            ? widget.activeColor
            : AppColors.border;

    final backgroundColor = widget.selected
        ? widget.activeColor.withAlpha(51)
        : _isFocused
            ? AppColors.surfaceHighlight
            : AppColors.surface;

    final textColor = widget.selected || _isFocused
        ? AppColors.textPrimary
        : AppColors.textSecondary;

    return AnimatedScale(
      scale: _isFocused ? 1.05 : 1.0,
      duration: const Duration(milliseconds: 120),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          autofocus: widget.autofocus,
          onTap: widget.onPressed,
          borderRadius: BorderRadius.circular(999),
          onFocusChange: (focused) {
            if (_isFocused != focused) {
              setState(() => _isFocused = focused);
            }
            if (focused) {
              Scrollable.ensureVisible(
                context,
                duration: const Duration(milliseconds: 180),
                alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
              );
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: borderColor,
                width: _isFocused ? 2.0 : 1.0,
              ),
              boxShadow: _isFocused
                  ? [
                      BoxShadow(
                        color: AppColors.cyan.withAlpha(71),
                        blurRadius: 12,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: 16,
                    color: widget.selected
                        ? widget.activeColor
                        : _isFocused
                            ? AppColors.cyan
                            : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.label,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13,
                    fontWeight:
                        widget.selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                if (widget.badge != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: widget.selected
                          ? widget.activeColor.withAlpha(82)
                          : AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      widget.badge!,
                      style: TextStyle(
                        color: widget.selected
                            ? Colors.white
                            : AppColors.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
