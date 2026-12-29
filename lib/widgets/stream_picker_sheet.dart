import 'package:flutter/material.dart';

import '../model/channel.dart';
import '../model/channel_stream.dart';
import '../theme/app_theme.dart';
import 'channel_avatar.dart';

enum StreamPickerAction {
  play,
  setDefault,
}

class StreamPickerResult {
  final int streamIndex;
  final StreamPickerAction action;

  const StreamPickerResult({
    required this.streamIndex,
    required this.action,
  });
}

/// Shows a responsive stream-option selector:
/// - Centered dialog on wide / Android TV screens
/// - Bottom sheet on mobile screens
Future<StreamPickerResult?> showStreamPickerModal(
  BuildContext context, {
  required Channel channel,
  required int selectedStreamIndex,
}) {
  final screenWidth = MediaQuery.of(context).size.width;
  final isWide = screenWidth >= 720;

  if (isWide) {
    return showDialog<StreamPickerResult>(
      context: context,
      barrierColor: Colors.black.withAlpha(191),
      builder: (context) => Dialog(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620, maxHeight: 560),
          child: StreamPickerSheet(
            channel: channel,
            selectedStreamIndex: selectedStreamIndex,
            isDialog: true,
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<StreamPickerResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    barrierColor: Colors.black.withAlpha(184),
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.38,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) => StreamPickerSheet(
        channel: channel,
        selectedStreamIndex: selectedStreamIndex,
        scrollController: scrollController,
        isDialog: false,
      ),
    ),
  );
}

class StreamPickerSheet extends StatelessWidget {
  final Channel channel;
  final int selectedStreamIndex;
  final ScrollController? scrollController;
  final bool isDialog;

  const StreamPickerSheet({
    super.key,
    required this.channel,
    required this.selectedStreamIndex,
    this.scrollController,
    this.isDialog = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isDialog)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
          child: Row(
            children: [
              ChannelAvatar(
                name: channel.name,
                logoUrl: channel.logoUrl,
                size: 46,
                borderRadius: 12,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      channel.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${channel.streamCount} streaming ${channel.streamCount == 1 ? 'option' : 'options'} · Select a source to play',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppColors.border),
        Expanded(
          child: ListView.separated(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            itemCount: channel.streams.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final stream = channel.streams[index];
              final isSelected = index == selectedStreamIndex;
              return _StreamOptionRow(
                index: index,
                stream: stream,
                isSelected: isSelected,
                autofocus: isSelected,
                onPlay: () {
                  Navigator.of(context).pop(
                    StreamPickerResult(
                      streamIndex: index,
                      action: StreamPickerAction.play,
                    ),
                  );
                },
                onSetDefault: () {
                  Navigator.of(context).pop(
                    StreamPickerResult(
                      streamIndex: index,
                      action: StreamPickerAction.setDefault,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _StreamOptionRow extends StatefulWidget {
  final int index;
  final ChannelStream stream;
  final bool isSelected;
  final bool autofocus;
  final VoidCallback onPlay;
  final VoidCallback onSetDefault;

  const _StreamOptionRow({
    required this.index,
    required this.stream,
    required this.isSelected,
    required this.autofocus,
    required this.onPlay,
    required this.onSetDefault,
  });

  @override
  State<_StreamOptionRow> createState() => _StreamOptionRowState();
}

class _StreamOptionRowState extends State<_StreamOptionRow> {
  bool _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final stream = widget.stream;
    final isHd = stream.isHd;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        autofocus: widget.autofocus,
        onTap: widget.onPlay,
        borderRadius: BorderRadius.circular(14),
        onFocusChange: (focused) {
          if (_isFocused != focused) {
            setState(() => _isFocused = focused);
          }
          if (focused) {
            Scrollable.ensureVisible(
              context,
              duration: const Duration(milliseconds: 160),
              alignment: 0.4,
            );
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: widget.isSelected
                ? AppColors.accentSoft
                : _isFocused
                    ? AppColors.surfaceHighlight
                    : AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _isFocused
                  ? AppColors.cyan
                  : widget.isSelected
                      ? AppColors.accent
                      : AppColors.border,
              width: _isFocused ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: widget.isSelected
                      ? AppColors.accent
                      : AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${widget.index + 1}',
                  style: TextStyle(
                    color: widget.isSelected
                        ? Colors.white
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _MiniBadge(
                          label: stream.qualityText,
                          background: isHd
                              ? AppColors.cyanSoft
                              : AppColors.surface,
                          foreground:
                              isHd ? AppColors.cyan : AppColors.textSecondary,
                        ),
                        if (stream.variantLabel != null &&
                            stream.variantLabel!.isNotEmpty &&
                            stream.variantLabel != stream.qualityText) ...[
                          const SizedBox(width: 6),
                          _MiniBadge(
                            label: stream.variantLabel!,
                            background: AppColors.surface,
                            foreground: AppColors.textPrimary,
                          ),
                        ],
                        if (widget.isSelected) ...[
                          const SizedBox(width: 6),
                          const _MiniBadge(
                            label: 'Default',
                            background: AppColors.accentSoft,
                            foreground: AppColors.accent,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      stream.hostLabel.isNotEmpty
                          ? stream.hostLabel
                          : stream.rawName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (stream.sourceCategory != null)
                          Text(
                            stream.sourceCategory!,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                            ),
                          ),
                        if (stream.isGeoBlocked)
                          const _InlineStatusTag(
                            icon: Icons.public_off_rounded,
                            label: 'Geo-blocked',
                            color: AppColors.amber,
                          ),
                        if (stream.isNot247)
                          const _InlineStatusTag(
                            icon: Icons.schedule_rounded,
                            label: 'Not 24/7',
                            color: AppColors.amber,
                          ),
                        if (stream.hasCustomHeaders)
                          const _InlineStatusTag(
                            icon: Icons.verified_user_outlined,
                            label: 'Custom Headers',
                            color: AppColors.emerald,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (!widget.isSelected)
                IconButton(
                  tooltip: 'Set as default stream',
                  onPressed: widget.onSetDefault,
                  icon: const Icon(
                    Icons.check_circle_outline_rounded,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                ),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: widget.isSelected
                      ? AppColors.accent
                      : AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  color:
                      widget.isSelected ? Colors.white : AppColors.textPrimary,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;

  const _MiniBadge({
    required this.label,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _InlineStatusTag extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _InlineStatusTag({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
