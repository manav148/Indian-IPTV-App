import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model/channel.dart';
import '../model/channel_stream.dart';
import '../theme/app_theme.dart';
import 'channel_avatar.dart';

class ChannelCard extends StatefulWidget {
  final Channel channel;
  final ChannelStream activeStream;
  final bool isFavorite;
  final bool isGridMode;
  final VoidCallback onTap;
  final VoidCallback onSelectStreamTap;
  final VoidCallback onToggleFavorite;

  const ChannelCard({
    super.key,
    required this.channel,
    required this.activeStream,
    required this.isFavorite,
    required this.isGridMode,
    required this.onTap,
    required this.onSelectStreamTap,
    required this.onToggleFavorite,
  });

  @override
  State<ChannelCard> createState() => _ChannelCardState();
}

class _ChannelCardState extends State<ChannelCard> {
  bool _isFocused = false;

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent) {
      // Android TV remote Menu / Info key opens the stream option picker.
      if (event.logicalKey == LogicalKeyboardKey.contextMenu ||
          event.logicalKey == LogicalKeyboardKey.info ||
          event.logicalKey == LogicalKeyboardKey.keyS) {
        widget.onSelectStreamTap();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyF) {
        widget.onToggleFavorite();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return widget.isGridMode ? _buildGridCard() : _buildListCard();
  }

  Widget _buildGridCard() {
    final channel = widget.channel;
    final activeStream = widget.activeStream;
    final qualityLabel = activeStream.qualityText;

    return AnimatedScale(
      scale: _isFocused ? 1.03 : 1.0,
      duration: const Duration(milliseconds: 130),
      child: Focus(
        onKeyEvent: _handleKeyEvent,
        skipTraversal: true,
        child: Material(
          color: Colors.transparent,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              color: _isFocused
                  ? AppColors.surfaceElevated
                  : AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isFocused ? AppColors.accent : AppColors.border,
                width: _isFocused ? 2.4 : 1.0,
              ),
              boxShadow: _isFocused
                  ? [
                      BoxShadow(
                        color: AppColors.accent.withAlpha(71),
                        blurRadius: 18,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: InkWell(
                    onTap: widget.onTap,
                    onLongPress: widget.onSelectStreamTap,
                    onFocusChange: _onFocusChanged,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ChannelAvatar(
                                name: channel.name,
                                logoUrl: channel.logoUrl,
                                size: 46,
                                borderRadius: 12,
                              ),
                              const Spacer(),
                              _QualityBadge(
                                label: qualityLabel,
                                isHd: activeStream.isHd,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            channel.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            activeStream.hostLabel.isNotEmpty
                                ? activeStream.hostLabel
                                : (channel.groupTitle ?? 'Live Stream'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Container(
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceElevated,
                    border: Border(
                      top: BorderSide(color: AppColors.border, width: 0.8),
                    ),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: _StreamPickerButton(
                          streamCount: channel.streamCount,
                          onTap: widget.onSelectStreamTap,
                        ),
                      ),
                      const SizedBox(width: 4),
                      _FavoriteIconButton(
                        isFavorite: widget.isFavorite,
                        onTap: widget.onToggleFavorite,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildListCard() {
    final channel = widget.channel;
    final activeStream = widget.activeStream;

    return Focus(
      onKeyEvent: _handleKeyEvent,
      skipTraversal: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          color: _isFocused ? AppColors.surfaceElevated : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _isFocused ? AppColors.accent : AppColors.border,
            width: _isFocused ? 2.2 : 1.0,
          ),
          boxShadow: _isFocused
              ? [
                  BoxShadow(
                    color: AppColors.accent.withAlpha(61),
                    blurRadius: 14,
                  ),
                ]
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: widget.onTap,
                onLongPress: widget.onSelectStreamTap,
                onFocusChange: _onFocusChanged,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                  child: Row(
                    children: [
                      ChannelAvatar(
                        name: channel.name,
                        logoUrl: channel.logoUrl,
                        size: 48,
                        borderRadius: 12,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    channel.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textPrimary,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _QualityBadge(
                                  label: activeStream.qualityText,
                                  isHd: activeStream.isHd,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              activeStream.shortSummary,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _StreamPickerButton(
                    streamCount: channel.streamCount,
                    onTap: widget.onSelectStreamTap,
                  ),
                  const SizedBox(width: 4),
                  _FavoriteIconButton(
                    isFavorite: widget.isFavorite,
                    onTap: widget.onToggleFavorite,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _onFocusChanged(bool focused) {
    if (_isFocused != focused) {
      setState(() => _isFocused = focused);
    }
    if (focused) {
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 180),
        alignment: 0.35,
      );
    }
  }
}

class _QualityBadge extends StatelessWidget {
  final String label;
  final bool isHd;

  const _QualityBadge({
    required this.label,
    required this.isHd,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: isHd ? AppColors.cyanSoft : AppColors.surfaceHighlight,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isHd
              ? AppColors.cyan.withAlpha(102)
              : AppColors.border,
          width: 0.8,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: isHd ? AppColors.cyan : AppColors.textSecondary,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _StreamPickerButton extends StatefulWidget {
  final int streamCount;
  final VoidCallback onTap;

  const _StreamPickerButton({
    required this.streamCount,
    required this.onTap,
  });

  @override
  State<_StreamPickerButton> createState() => _StreamPickerButtonState();
}

class _StreamPickerButtonState extends State<_StreamPickerButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final hasMultiple = widget.streamCount > 1;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(8),
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: _focused
                ? AppColors.cyanSoft
                : hasMultiple
                    ? AppColors.accentSoft
                    : AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _focused
                  ? AppColors.cyan
                  : hasMultiple
                      ? AppColors.accent.withAlpha(115)
                      : AppColors.border,
              width: _focused ? 1.8 : 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.layers_rounded,
                size: 13,
                color: _focused
                    ? AppColors.cyan
                    : hasMultiple
                        ? AppColors.accent
                        : AppColors.textMuted,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  hasMultiple
                      ? '${widget.streamCount} streams'
                      : '1 stream',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _focused
                        ? AppColors.cyan
                        : hasMultiple
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (hasMultiple) ...[
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 14,
                  color: _focused ? AppColors.cyan : AppColors.accent,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FavoriteIconButton extends StatefulWidget {
  final bool isFavorite;
  final VoidCallback onTap;

  const _FavoriteIconButton({
    required this.isFavorite,
    required this.onTap,
  });

  @override
  State<_FavoriteIconButton> createState() => _FavoriteIconButtonState();
}

class _FavoriteIconButtonState extends State<_FavoriteIconButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(8),
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: _focused ? AppColors.cyanSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: _focused
                ? Border.all(color: AppColors.cyan, width: 1.5)
                : null,
          ),
          child: Icon(
            widget.isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
            size: 18,
            color: widget.isFavorite
                ? AppColors.amber
                : _focused
                    ? AppColors.cyan
                    : AppColors.textMuted,
          ),
        ),
      ),
    );
  }
}
