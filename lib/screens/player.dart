import 'dart:async';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../model/channel.dart';
import '../model/channel_stream.dart';
import '../theme/app_theme.dart';
import '../widgets/channel_avatar.dart';
import '../widgets/stream_picker_sheet.dart';

class Player extends StatefulWidget {
  final Channel channel;
  final int initialStreamIndex;
  final bool isFavorite;
  final VoidCallback? onToggleFavorite;
  final ValueChanged<int>? onStreamSelected;

  const Player({
    super.key,
    required this.channel,
    this.initialStreamIndex = 0,
    this.isFavorite = false,
    this.onToggleFavorite,
    this.onStreamSelected,
  });

  @override
  State<Player> createState() => _PlayerState();
}

class _PlayerState extends State<Player> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;

  late int _activeStreamIndex;
  late bool _isFavorite;
  final Set<int> _failedStreamIndices = {};

  bool _isLoading = true;
  bool _hasError = false;
  bool _isPlaying = false;
  bool _isFullscreen = false;
  bool _showSidePanel = true;
  String? _errorDetail;

  int _loadGeneration = 0;

  ChannelStream get _activeStream => widget.channel.streams[_activeStreamIndex];

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.isFavorite;
    final maxIdx = widget.channel.streams.length - 1;
    _activeStreamIndex = widget.initialStreamIndex.clamp(0, maxIdx);
    _loadStream(_activeStreamIndex);
  }

  @override
  void dispose() {
    _loadGeneration++;
    _disposeControllers();
    _exitSystemFullscreen();
    WakelockPlus.disable();
    super.dispose();
  }

  void _disposeControllers() {
    final oldVideo = _videoController;
    final oldChewie = _chewieController;
    _videoController = null;
    _chewieController = null;

    oldVideo?.removeListener(_onVideoUpdate);
    oldChewie?.dispose();
    oldVideo?.dispose();
  }

  Future<void> _loadStream(int index) async {
    if (index < 0 || index >= widget.channel.streams.length) return;

    final generation = ++_loadGeneration;
    _disposeControllers();

    setState(() {
      _activeStreamIndex = index;
      _isLoading = true;
      _hasError = false;
      _isPlaying = false;
      _errorDetail = null;
    });

    widget.onStreamSelected?.call(index);

    final stream = widget.channel.streams[index];
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(stream.streamUrl),
      httpHeaders: stream.httpHeaders,
    );

    try {
      await controller.initialize().timeout(const Duration(seconds: 20));
      if (!mounted || generation != _loadGeneration) {
        await controller.dispose();
        return;
      }

      final aspectRatio = controller.value.aspectRatio > 0
          ? controller.value.aspectRatio
          : 16 / 9;

      final chewie = ChewieController(
        videoPlayerController: controller,
        autoInitialize: false,
        isLive: true,
        autoPlay: true,
        aspectRatio: aspectRatio,
        showOptions: false,
        allowFullScreen: true,
        allowMuting: true,
        customControls: const MaterialDesktopControls(
          showPlayButton: false,
        ),
      );

      controller.addListener(_onVideoUpdate);
      _videoController = controller;
      _chewieController = chewie;
      _failedStreamIndices.remove(index);

      await WakelockPlus.enable();

      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoading = false;
        _hasError = false;
        _isPlaying = true;
      });
    } catch (e) {
      await controller.dispose();
      if (!mounted || generation != _loadGeneration) return;
      _failedStreamIndices.add(index);
      await WakelockPlus.disable();
      setState(() {
        _isLoading = false;
        _hasError = true;
        _isPlaying = false;
        _errorDetail = e is TimeoutException
            ? 'Stream timed out while connecting.'
            : 'Stream could not be played right now.';
      });
    }
  }

  void _onVideoUpdate() {
    final controller = _videoController;
    if (controller == null || !mounted) return;
    final value = controller.value;

    if (value.hasError && !_hasError) {
      _failedStreamIndices.add(_activeStreamIndex);
      WakelockPlus.disable();
      setState(() {
        _hasError = true;
        _isLoading = false;
        _isPlaying = false;
        _errorDetail = value.errorDescription ?? 'Playback error occurred.';
      });
      return;
    }

    if (value.isPlaying != _isPlaying) {
      setState(() => _isPlaying = value.isPlaying);
      if (value.isPlaying) {
        WakelockPlus.enable();
      } else {
        WakelockPlus.disable();
      }
    }
  }

  void _togglePlayPause() {
    final controller = _videoController;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
  }

  void _switchToNextStream({bool preferUntried = false}) {
    final count = widget.channel.streams.length;
    if (count <= 1) return;

    if (preferUntried) {
      for (var offset = 1; offset < count; offset++) {
        final candidate = (_activeStreamIndex + offset) % count;
        if (!_failedStreamIndices.contains(candidate)) {
          _loadStream(candidate);
          return;
        }
      }
    }

    _loadStream((_activeStreamIndex + 1) % count);
  }

  void _switchToPreviousStream() {
    final count = widget.channel.streams.length;
    if (count <= 1) return;
    _loadStream((_activeStreamIndex - 1 + count) % count);
  }

  void _toggleFullscreen() {
    setState(() {
      _isFullscreen = !_isFullscreen;
    });
    if (_isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      _exitSystemFullscreen();
    }
  }

  void _exitSystemFullscreen() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> _openStreamModal() async {
    final result = await showStreamPickerModal(
      context,
      channel: widget.channel,
      selectedStreamIndex: _activeStreamIndex,
    );
    if (!mounted || result == null) return;
    if (result.streamIndex != _activeStreamIndex || _hasError) {
      _loadStream(result.streamIndex);
    }
  }

  KeyEventResult _handleRemoteKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.mediaPlayPause ||
        key == LogicalKeyboardKey.space) {
      _togglePlayPause();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.channelUp ||
        key == LogicalKeyboardKey.pageUp) {
      _switchToNextStream();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.channelDown ||
        key == LogicalKeyboardKey.pageDown) {
      _switchToPreviousStream();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.contextMenu ||
        key == LogicalKeyboardKey.info) {
      _openStreamModal();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && _isFullscreen) {
      _toggleFullscreen();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isFullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isFullscreen) {
          _toggleFullscreen();
        }
      },
      child: Focus(
        onKeyEvent: _handleRemoteKey,
        skipTraversal: true,
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: _isFullscreen
              ? null
              : AppBar(
                  backgroundColor: AppColors.background,
                  titleSpacing: 0,
                  title: Row(
                    children: [
                      ChannelAvatar(
                        name: widget.channel.name,
                        logoUrl: widget.channel.logoUrl,
                        size: 34,
                        borderRadius: 9,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.channel.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Stream ${_activeStreamIndex + 1} of ${widget.channel.streamCount} · ${_activeStream.shortSummary}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    if (widget.onToggleFavorite != null)
                      IconButton(
                        tooltip: _isFavorite
                            ? 'Remove from favorites'
                            : 'Add to favorites',
                        onPressed: () {
                          setState(() => _isFavorite = !_isFavorite);
                          widget.onToggleFavorite?.call();
                        },
                        icon: Icon(
                          _isFavorite
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: _isFavorite
                              ? AppColors.amber
                              : AppColors.textSecondary,
                        ),
                      ),
                    const SizedBox(width: 6),
                  ],
                ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 780;

              if (_isFullscreen) {
                return _buildFullscreenView();
              }

              if (isWide) {
                return Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                        child: Column(
                          children: [
                            Expanded(
                              child: Center(child: _buildVideoStage()),
                            ),
                            const SizedBox(height: 14),
                            _buildControlBar(isWide: true),
                          ],
                        ),
                      ),
                    ),
                    if (_showSidePanel)
                      Container(
                        width: 340,
                        decoration: const BoxDecoration(
                          color: AppColors.surface,
                          border: Border(
                            left: BorderSide(color: AppColors.border),
                          ),
                        ),
                        child: _buildStreamOptionsList(),
                      ),
                  ],
                );
              }

              // Mobile portrait layout
              return Column(
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: _buildVideoStage(),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                    child: _buildControlBar(isWide: false),
                  ),
                  const Divider(height: 1, color: AppColors.border),
                  Expanded(
                    child: _buildStreamOptionsList(),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFullscreenView() {
    return Stack(
      children: [
        Positioned.fill(
          child: Container(
            color: Colors.black,
            alignment: Alignment.center,
            child: _buildVideoStage(isFullscreen: true),
          ),
        ),
        Positioned(
          top: 16,
          right: 16,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.channel.hasMultipleStreams) ...[
                _PlayerActionButton(
                  icon: Icons.layers_rounded,
                  label:
                      'Stream ${_activeStreamIndex + 1}/${widget.channel.streamCount}',
                  onPressed: _openStreamModal,
                ),
                const SizedBox(width: 8),
              ],
              _PlayerActionButton(
                icon: Icons.fullscreen_exit_rounded,
                label: 'Exit',
                autofocus: true,
                onPressed: _toggleFullscreen,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVideoStage({bool isFullscreen = false}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(isFullscreen ? 0 : 14),
      child: Container(
        color: Colors.black,
        width: double.infinity,
        height: double.infinity,
        child: _isLoading
            ? _buildLoadingOverlay()
            : _hasError
                ? _buildErrorOverlay()
                : _chewieController != null
                    ? Chewie(controller: _chewieController!)
                    : _buildErrorOverlay(),
      ),
    );
  }

  Widget _buildLoadingOverlay() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: AppColors.accent),
          const SizedBox(height: 14),
          Text(
            'Connecting to Stream ${_activeStreamIndex + 1}...',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _activeStream.shortSummary,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorOverlay() {
    final hasOtherStreams = widget.channel.hasMultipleStreams;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.signal_wifi_statusbar_connected_no_internet_4_rounded,
              color: AppColors.danger,
              size: 42,
            ),
            const SizedBox(height: 10),
            const Text(
              'Stream Unavailable',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _errorDetail ?? 'Could not connect to this stream source.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (hasOtherStreams)
                  FilledButton.icon(
                    autofocus: true,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _switchToNextStream(preferUntried: true),
                    icon: const Icon(Icons.skip_next_rounded),
                    label: const Text('Try Next Stream'),
                  ),
                OutlinedButton.icon(
                  autofocus: !hasOtherStreams,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                  ),
                  onPressed: () => _loadStream(_activeStreamIndex),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlBar({required bool isWide}) {
    final hasMultiple = widget.channel.hasMultipleStreams;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _PlayerActionButton(
            icon: _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            label: _isPlaying ? 'Pause' : 'Play',
            isPrimary: true,
            autofocus: true,
            onPressed: _isLoading || _hasError ? null : _togglePlayPause,
          ),
          const SizedBox(width: 8),
          if (hasMultiple) ...[
            _PlayerActionButton(
              icon: Icons.skip_previous_rounded,
              label: 'Prev',
              onPressed: _switchToPreviousStream,
            ),
            const SizedBox(width: 8),
            _PlayerActionButton(
              icon: Icons.skip_next_rounded,
              label: 'Next Stream',
              onPressed: _switchToNextStream,
            ),
            const SizedBox(width: 8),
          ],
          _PlayerActionButton(
            icon: Icons.refresh_rounded,
            label: 'Reload',
            onPressed: () => _loadStream(_activeStreamIndex),
          ),
          const SizedBox(width: 8),
          if (isWide) ...[
            _PlayerActionButton(
              icon: Icons.layers_rounded,
              label: _showSidePanel
                  ? 'Hide Streams'
                  : 'Streams (${widget.channel.streamCount})',
              onPressed: () => setState(() => _showSidePanel = !_showSidePanel),
            ),
            const SizedBox(width: 8),
          ],
          _PlayerActionButton(
            icon: Icons.fullscreen_rounded,
            label: 'Fullscreen',
            onPressed: _toggleFullscreen,
          ),
        ],
      ),
    );
  }

  Widget _buildStreamOptionsList() {
    final streams = widget.channel.streams;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            children: [
              const Icon(
                Icons.layers_rounded,
                size: 18,
                color: AppColors.accent,
              ),
              const SizedBox(width: 8),
              Text(
                'Streaming Options (${streams.length})',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _hasError
                      ? AppColors.dangerSoft
                      : _isLoading
                          ? AppColors.amberSoft
                          : AppColors.emeraldSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _hasError
                      ? 'OFFLINE'
                      : _isLoading
                          ? 'LOADING'
                          : 'LIVE',
                  style: TextStyle(
                    color: _hasError
                        ? AppColors.danger
                        : _isLoading
                            ? AppColors.amber
                            : AppColors.emerald,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
            itemCount: streams.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final stream = streams[index];
              final isActive = index == _activeStreamIndex;
              final isFailed = _failedStreamIndices.contains(index);
              return _PlayerStreamTile(
                index: index,
                stream: stream,
                isActive: isActive,
                isLoading: isActive && _isLoading,
                isFailed: isFailed,
                onTap: () => _loadStream(index),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PlayerActionButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool isPrimary;
  final bool autofocus;

  const _PlayerActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.isPrimary = false,
    this.autofocus = false,
  });

  @override
  State<_PlayerActionButton> createState() => _PlayerActionButtonState();
}

class _PlayerActionButtonState extends State<_PlayerActionButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null;
    final bgColor = widget.isPrimary
        ? AppColors.accent
        : _focused
            ? AppColors.surfaceHighlight
            : AppColors.surfaceElevated;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        autofocus: widget.autofocus,
        onTap: widget.onPressed,
        borderRadius: BorderRadius.circular(10),
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: disabled ? AppColors.surface : bgColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _focused
                  ? AppColors.cyan
                  : widget.isPrimary
                      ? AppColors.accent
                      : AppColors.border,
              width: _focused ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 18,
                color: disabled
                    ? AppColors.textMuted
                    : widget.isPrimary
                        ? Colors.white
                        : AppColors.textPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  color: disabled
                      ? AppColors.textMuted
                      : widget.isPrimary
                          ? Colors.white
                          : AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayerStreamTile extends StatefulWidget {
  final int index;
  final ChannelStream stream;
  final bool isActive;
  final bool isLoading;
  final bool isFailed;
  final VoidCallback onTap;

  const _PlayerStreamTile({
    required this.index,
    required this.stream,
    required this.isActive,
    required this.isLoading,
    required this.isFailed,
    required this.onTap,
  });

  @override
  State<_PlayerStreamTile> createState() => _PlayerStreamTileState();
}

class _PlayerStreamTileState extends State<_PlayerStreamTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final stream = widget.stream;
    final borderColor = _focused
        ? AppColors.cyan
        : widget.isActive
            ? AppColors.accent
            : widget.isFailed
                ? AppColors.danger.withAlpha(110)
                : AppColors.border;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(12),
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
          if (focused) {
            Scrollable.ensureVisible(
              context,
              duration: const Duration(milliseconds: 150),
              alignment: 0.4,
            );
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: widget.isActive
                ? AppColors.accentSoft
                : _focused
                    ? AppColors.surfaceHighlight
                    : AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: _focused ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: widget.isActive
                      ? AppColors.accent
                      : widget.isFailed
                          ? AppColors.dangerSoft
                          : AppColors.surface,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: widget.isLoading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        '${widget.index + 1}',
                        style: TextStyle(
                          color: widget.isActive
                              ? Colors.white
                              : widget.isFailed
                                  ? AppColors.danger
                                  : AppColors.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: stream.isHd
                                ? AppColors.cyanSoft
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            stream.qualityText,
                            style: TextStyle(
                              color: stream.isHd
                                  ? AppColors.cyan
                                  : AppColors.textSecondary,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (stream.variantLabel != null &&
                            stream.variantLabel!.isNotEmpty &&
                            stream.variantLabel != stream.qualityText) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              stream.variantLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        if (widget.isFailed) ...[
                          const SizedBox(width: 6),
                          const Text(
                            'Failed',
                            style: TextStyle(
                              color: AppColors.danger,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      stream.hostLabel.isNotEmpty
                          ? stream.hostLabel
                          : stream.rawName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (stream.isGeoBlocked || stream.isNot247)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          [
                            if (stream.isGeoBlocked) 'Geo-blocked',
                            if (stream.isNot247) 'Not 24/7',
                          ].join(' · '),
                          style: const TextStyle(
                            color: AppColors.amber,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                widget.isActive
                    ? Icons.graphic_eq_rounded
                    : Icons.play_circle_outline_rounded,
                size: 20,
                color: widget.isActive
                    ? AppColors.accent
                    : _focused
                        ? AppColors.cyan
                        : AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
