import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model/channel.dart';
import '../model/stream_source.dart';
import '../provider/channels_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/channel_card.dart';
import '../widgets/focusable_pill.dart';
import '../widgets/stream_picker_sheet.dart';
import 'player.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final ChannelsProvider _channelsProvider = ChannelsProvider();
  final TextEditingController _searchController = TextEditingController();
  late final FocusNode _searchFocusNode;
  final FocusNode _searchButtonFocusNode = FocusNode();
  final FocusNode _categoriesFocusNode = FocusNode();
  final FocusNode _resultsFocusNode = FocusNode();

  List<StreamSource> _streamSources = [];
  StreamSource? _selectedSource; // null represents "All Categories"
  List<Channel> _filteredChannels = [];

  ChannelFilter _activeFilter = ChannelFilter.all;
  ChannelSort _activeSort = ChannelSort.alphabetical;
  bool? _userGridPreference;

  bool _isEditingSearch = false;
  bool _isLoadingSources = true;
  bool _isLoadingChannels = false;
  String? _errorMessage;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _searchFocusNode = FocusNode(onKeyEvent: _handleSearchTextFieldKey);
    _searchFocusNode.addListener(_onSearchFocusChanged);
    _initialize();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _searchFocusNode.dispose();
    _searchButtonFocusNode.dispose();
    _categoriesFocusNode.dispose();
    _resultsFocusNode.dispose();
    _channelsProvider.dispose();
    super.dispose();
  }

  void _onSearchFocusChanged() {
    if (!_searchFocusNode.hasFocus && _isEditingSearch && mounted) {
      setState(() => _isEditingSearch = false);
    }
  }

  void _startEditingSearch() {
    if (_isEditingSearch) {
      _searchFocusNode.requestFocus();
      return;
    }
    setState(() => _isEditingSearch = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  bool _focusFirstFocusableDescendant(FocusNode container) {
    for (final node in container.descendants) {
      if (node.canRequestFocus && !node.skipTraversal) {
        node.requestFocus();
        return true;
      }
    }
    return false;
  }

  void _stopEditingSearch({
    bool moveDown = false,
    bool moveUp = false,
    bool jumpToResults = false,
  }) {
    if (_isEditingSearch) {
      setState(() => _isEditingSearch = false);
    }
    _searchFocusNode.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (jumpToResults && _filteredChannels.isNotEmpty) {
        if (_focusFirstFocusableDescendant(_resultsFocusNode)) return;
      }
      if (moveDown) {
        if (_focusFirstFocusableDescendant(_categoriesFocusNode)) return;
        if (_focusFirstFocusableDescendant(_resultsFocusNode)) return;
        FocusScope.of(context).focusInDirection(TraversalDirection.down);
      } else if (moveUp) {
        _searchButtonFocusNode.requestFocus();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            FocusScope.of(context).focusInDirection(TraversalDirection.up);
          }
        });
      } else {
        _searchButtonFocusNode.requestFocus();
      }
    });
  }

  KeyEventResult _handleSearchTextFieldKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _stopEditingSearch(moveDown: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _stopEditingSearch(moveUp: true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) {
      _stopEditingSearch();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _initialize() async {
    setState(() {
      _isLoadingSources = true;
      _errorMessage = null;
    });

    final sources = await _channelsProvider.fetchStreamSources();
    if (!mounted) return;

    setState(() {
      _streamSources = sources;
      _isLoadingSources = false;
    });

    if (sources.isNotEmpty) {
      await _selectSource(sources.first);
    }
  }

  Future<void> _selectSource(
    StreamSource? source, {
    bool forceRefresh = false,
  }) async {
    setState(() {
      _selectedSource = source;
      _isLoadingChannels = true;
      _errorMessage = null;
    });

    try {
      if (source == null) {
        await _channelsProvider.fetchAllSources(
          _streamSources,
          forceRefresh: forceRefresh,
        );
      } else {
        await _channelsProvider.fetchM3UFile(
          source.streamUrl,
          sourceCategory: source.name,
          forceRefresh: forceRefresh,
        );
      }

      if (!mounted) return;
      _applyFilters();
      setState(() => _isLoadingChannels = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingChannels = false;
        _errorMessage =
            'Unable to load channels. Check your internet connection and try again.';
      });
    }
  }

  void _applyFilters() {
    final results = _channelsProvider.filterChannels(
      _searchController.text,
      filter: _activeFilter,
      sort: _activeSort,
    );
    setState(() {
      _filteredChannels = results;
    });
  }

  void _onSearchChanged(String value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 90), () {
      if (mounted) {
        _applyFilters();
      }
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _applyFilters();
  }

  void _resetAllFilters() {
    _searchController.clear();
    setState(() {
      _activeFilter = ChannelFilter.all;
    });
    _applyFilters();
  }

  Future<void> _openPlayer(Channel channel, {int? streamIndex}) async {
    final startIndex =
        streamIndex ?? _channelsProvider.getSelectedStreamIndex(channel);

    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (context) => Player(
          channel: channel,
          initialStreamIndex: startIndex,
          isFavorite: _channelsProvider.isFavorite(channel.id),
          onToggleFavorite: () {
            _channelsProvider.toggleFavorite(channel.id);
            if (mounted) _applyFilters();
          },
          onStreamSelected: (index) {
            if (index >= 0 && index < channel.streams.length) {
              _channelsProvider.setPreferredStream(
                channel.id,
                channel.streams[index].streamUrl,
              );
              if (mounted) setState(() {});
            }
          },
        ),
      ),
    );
  }

  Future<void> _openStreamPicker(Channel channel) async {
    final currentIndex = _channelsProvider.getSelectedStreamIndex(channel);
    final result = await showStreamPickerModal(
      context,
      channel: channel,
      selectedStreamIndex: currentIndex,
    );

    if (!mounted || result == null) return;
    final chosen = channel.streams[result.streamIndex];
    _channelsProvider.setPreferredStream(channel.id, chosen.streamUrl);
    setState(() {});

    if (result.action == StreamPickerAction.play) {
      await _openPlayer(channel, streamIndex: result.streamIndex);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${channel.name}: default set to ${chosen.shortSummary}',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _showSortDialog() async {
    final chosen = await showDialog<ChannelSort>(
      context: context,
      barrierColor: Colors.black.withAlpha(185),
      builder: (context) => Dialog(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    'Sort Channels',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _SortOptionTile(
                  label: 'Alphabetical (A–Z)',
                  subtitle: 'Sort channels by name',
                  icon: Icons.sort_by_alpha_rounded,
                  selected: _activeSort == ChannelSort.alphabetical,
                  autofocus: _activeSort == ChannelSort.alphabetical,
                  onTap: () => Navigator.pop(context, ChannelSort.alphabetical),
                ),
                const SizedBox(height: 8),
                _SortOptionTile(
                  label: 'Most Stream Options',
                  subtitle: 'Channels with the most backups first',
                  icon: Icons.layers_rounded,
                  selected: _activeSort == ChannelSort.mostStreams,
                  autofocus: _activeSort == ChannelSort.mostStreams,
                  onTap: () => Navigator.pop(context, ChannelSort.mostStreams),
                ),
                const SizedBox(height: 8),
                _SortOptionTile(
                  label: 'Highest Quality First',
                  subtitle: '4K & 1080p HD channels at the top',
                  icon: Icons.hd_rounded,
                  selected: _activeSort == ChannelSort.hdFirst,
                  autofocus: _activeSort == ChannelSort.hdFirst,
                  onTap: () => Navigator.pop(context, ChannelSort.hdFirst),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (chosen != null && chosen != _activeSort) {
      setState(() => _activeSort = chosen);
      _applyFilters();
    }
  }

  int get _totalStreamCount {
    var count = 0;
    for (final channel in _channelsProvider.channels) {
      count += channel.streamCount;
    }
    return count;
  }

  int get _filteredStreamCount {
    var count = 0;
    for (final channel in _filteredChannels) {
      count += channel.streamCount;
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final isWide = width >= 720;
            final isGridMode = _userGridPreference ?? isWide;
            final crossAxisCount = _calculateGridColumns(width);
            final horizontalPadding = isWide ? 24.0 : 14.0;

            return Column(
              children: [
                _buildHeader(
                  isWide: isWide,
                  isGridMode: isGridMode,
                  horizontalPadding: horizontalPadding,
                ),
                _buildSearchAndControls(
                  isWide: isWide,
                  horizontalPadding: horizontalPadding,
                ),
                _buildCategoryAndFilterBars(
                  horizontalPadding: horizontalPadding,
                ),
                Expanded(
                  child: _buildBody(
                    isGridMode: isGridMode,
                    crossAxisCount: crossAxisCount,
                    horizontalPadding: horizontalPadding,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  int _calculateGridColumns(double width) {
    if (width >= 1280) return 5;
    if (width >= 960) return 4;
    if (width >= 640) return 3;
    return 2;
  }

  Widget _buildHeader({
    required bool isWide,
    required bool isGridMode,
    required double horizontalPadding,
  }) {
    final totalChannels = _channelsProvider.channels.length;
    final totalStreams = _totalStreamCount;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        isWide ? 16 : 12,
        horizontalPadding,
        8,
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.accent, Color(0xFFE11D48)],
              ),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withAlpha(80),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.live_tv_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Indian IPTV',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  _isLoadingChannels || _isLoadingSources
                      ? 'Fetching live channels...'
                      : '$totalChannels channels clubbed · $totalStreams streams',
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
          _HeaderIconButton(
            tooltip: 'Sort channels',
            icon: Icons.sort_rounded,
            onPressed: _showSortDialog,
          ),
          const SizedBox(width: 6),
          _HeaderIconButton(
            tooltip: isGridMode ? 'Switch to list view' : 'Switch to grid view',
            icon: isGridMode
                ? Icons.view_list_rounded
                : Icons.grid_view_rounded,
            onPressed: () {
              setState(() => _userGridPreference = !isGridMode);
            },
          ),
          const SizedBox(width: 6),
          _HeaderIconButton(
            tooltip: 'Refresh playlists',
            icon: Icons.refresh_rounded,
            onPressed: _isLoadingChannels
                ? null
                : () => _selectSource(_selectedSource, forceRefresh: true),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndControls({
    required bool isWide,
    required double horizontalPadding,
  }) {
    final query = _searchController.text;
    final hasQuery = query.trim().isNotEmpty;
    final hintText = isWide
        ? 'Search channels, HD, language, sports, or server...'
        : 'Search channels, HD, server...';

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 4, horizontalPadding, 10),
      child: _isEditingSearch
          ? TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              autofocus: true,
              onChanged: _onSearchChanged,
              onSubmitted: (_) => _stopEditingSearch(jumpToResults: true),
              textInputAction: TextInputAction.search,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
              ),
              decoration: InputDecoration(
                hintText: hintText,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasQuery)
                      IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: _clearSearch,
                      ),
                    IconButton(
                      tooltip: 'Done searching',
                      icon: const Icon(Icons.check_rounded),
                      onPressed: () =>
                          _stopEditingSearch(jumpToResults: hasQuery),
                    ),
                  ],
                ),
              ),
            )
          : _FocusableSearchTrigger(
              focusNode: _searchButtonFocusNode,
              query: query,
              hintText: hintText,
              isWide: isWide,
              onActivate: _startEditingSearch,
              onClear: hasQuery ? _clearSearch : null,
            ),
    );
  }

  Widget _buildCategoryAndFilterBars({
    required double horizontalPadding,
  }) {
    final favoriteCount = _channelsProvider.favoriteChannelIds.length;
    final hasActiveSearchOrFilter = _searchController.text.trim().isNotEmpty ||
        _activeFilter != ChannelFilter.all;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Stream Categories Row
        if (_streamSources.isNotEmpty)
          FocusTraversalGroup(
            child: Focus(
              focusNode: _categoriesFocusNode,
              canRequestFocus: false,
              skipTraversal: true,
              child: SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                  children: [
                    FocusablePill(
                      label: 'All Categories',
                      icon: Icons.public_rounded,
                      selected: _selectedSource == null,
                      onPressed: () {
                        if (_selectedSource != null) {
                          _selectSource(null);
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    ..._streamSources.asMap().entries.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FocusablePill(
                          label: entry.value.name,
                          icon: _iconForCategory(entry.value.name),
                          selected: _selectedSource == entry.value,
                          autofocus: entry.key == 0,
                          onPressed: () {
                            if (_selectedSource != entry.value) {
                              _selectSource(entry.value);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        // Quick Filter Chips Row + Result count
        FocusTraversalGroup(
          child: SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              children: [
                FocusablePill(
                  label: 'All',
                  selected: _activeFilter == ChannelFilter.all,
                  activeColor: AppColors.cyan,
                  onPressed: () {
                    setState(() => _activeFilter = ChannelFilter.all);
                    _applyFilters();
                  },
                ),
                const SizedBox(width: 8),
                FocusablePill(
                  label: 'HD / 4K',
                  icon: Icons.hd_rounded,
                  selected: _activeFilter == ChannelFilter.hd,
                  activeColor: AppColors.cyan,
                  onPressed: () {
                    setState(() => _activeFilter = ChannelFilter.hd);
                    _applyFilters();
                  },
                ),
                const SizedBox(width: 8),
                FocusablePill(
                  label: 'Multi-Stream',
                  icon: Icons.layers_rounded,
                  selected: _activeFilter == ChannelFilter.multiStream,
                  activeColor: AppColors.cyan,
                  onPressed: () {
                    setState(() => _activeFilter = ChannelFilter.multiStream);
                    _applyFilters();
                  },
                ),
                const SizedBox(width: 8),
                FocusablePill(
                  label: 'Favorites',
                  icon: Icons.star_rounded,
                  badge: favoriteCount > 0 ? '$favoriteCount' : null,
                  selected: _activeFilter == ChannelFilter.favorites,
                  activeColor: AppColors.amber,
                  onPressed: () {
                    setState(() => _activeFilter = ChannelFilter.favorites);
                    _applyFilters();
                  },
                ),
              ],
            ),
          ),
        ),
        if (!_isLoadingChannels && !_isLoadingSources && _errorMessage == null)
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              8,
              horizontalPadding,
              6,
            ),
            child: Row(
              children: [
                Text(
                  'Showing ${_filteredChannels.length} ${_filteredChannels.length == 1 ? 'channel' : 'channels'} ($_filteredStreamCount streams)',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                if (hasActiveSearchOrFilter)
                  InkWell(
                    onTap: _resetAllFilters,
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text(
                        'Reset filters',
                        style: TextStyle(
                          color: AppColors.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildBody({
    required bool isGridMode,
    required int crossAxisCount,
    required double horizontalPadding,
  }) {
    if (_isLoadingSources || _isLoadingChannels) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              _selectedSource == null
                  ? 'Loading & clubbing all channels...'
                  : 'Loading ${_selectedSource!.name} channels...',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                size: 48,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                ),
                onPressed: () =>
                    _selectSource(_selectedSource, forceRefresh: true),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_filteredChannels.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _activeFilter == ChannelFilter.favorites
                    ? Icons.star_outline_rounded
                    : Icons.search_off_rounded,
                size: 52,
                color: AppColors.textMuted,
              ),
              const SizedBox(height: 12),
              Text(
                _activeFilter == ChannelFilter.favorites
                    ? 'No favorite channels yet'
                    : 'No channels match your search',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _activeFilter == ChannelFilter.favorites
                    ? 'Tap the star icon on any channel to bookmark it here.'
                    : 'Try a different keyword or reset active filters.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: _resetAllFilters,
                child: const Text('Reset Search & Filters'),
              ),
            ],
          ),
        ),
      );
    }

    return FocusTraversalGroup(
      child: Focus(
        focusNode: _resultsFocusNode,
        canRequestFocus: false,
        skipTraversal: true,
        child: RefreshIndicator(
          color: AppColors.accent,
          backgroundColor: AppColors.surfaceElevated,
          onRefresh: () => _selectSource(_selectedSource, forceRefresh: true),
          child: isGridMode
              ? GridView.builder(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    6,
                    horizontalPadding,
                    24,
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.96,
                  ),
                  itemCount: _filteredChannels.length,
                  itemBuilder: (context, index) => _buildChannelItem(
                    _filteredChannels[index],
                    isGridMode: true,
                  ),
                )
              : ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    6,
                    horizontalPadding,
                    24,
                  ),
                  itemCount: _filteredChannels.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) => _buildChannelItem(
                    _filteredChannels[index],
                    isGridMode: false,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildChannelItem(Channel channel, {required bool isGridMode}) {
    final activeStream = _channelsProvider.getSelectedStream(channel);
    final isFav = _channelsProvider.isFavorite(channel.id);

    return ChannelCard(
      channel: channel,
      activeStream: activeStream,
      isFavorite: isFav,
      isGridMode: isGridMode,
      onTap: () => _openPlayer(channel),
      onSelectStreamTap: () => _openStreamPicker(channel),
      onToggleFavorite: () {
        _channelsProvider.toggleFavorite(channel.id);
        _applyFilters();
      },
    );
  }

  IconData _iconForCategory(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('sport')) return Icons.sports_cricket_rounded;
    if (lower.contains('news')) return Icons.newspaper_rounded;
    if (lower.contains('music')) return Icons.music_note_rounded;
    if (lower.contains('movie')) return Icons.movie_rounded;
    return Icons.tv_rounded;
  }
}

class _HeaderIconButton extends StatefulWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    this.onPressed,
  });

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onPressed,
          borderRadius: BorderRadius.circular(12),
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _focused ? AppColors.surfaceHighlight : AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _focused ? AppColors.cyan : AppColors.border,
                width: _focused ? 2.0 : 1.0,
              ),
            ),
            child: Icon(
              widget.icon,
              size: 20,
              color: widget.onPressed == null
                  ? AppColors.textMuted
                  : _focused
                      ? AppColors.cyan
                      : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _SortOptionTile extends StatefulWidget {
  final String label;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final bool autofocus;
  final VoidCallback onTap;

  const _SortOptionTile({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.autofocus,
    required this.onTap,
  });

  @override
  State<_SortOptionTile> createState() => _SortOptionTileState();
}

class _SortOptionTileState extends State<_SortOptionTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        autofocus: widget.autofocus,
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(12),
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: widget.selected
                ? AppColors.accentSoft
                : _focused
                    ? AppColors.surfaceHighlight
                    : AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _focused
                  ? AppColors.cyan
                  : widget.selected
                      ? AppColors.accent
                      : AppColors.border,
              width: _focused ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 20,
                color: widget.selected
                    ? AppColors.accent
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.selected)
                const Icon(
                  Icons.check_rounded,
                  color: AppColors.accent,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FocusableSearchTrigger extends StatefulWidget {
  final FocusNode focusNode;
  final String query;
  final String hintText;
  final bool isWide;
  final VoidCallback onActivate;
  final VoidCallback? onClear;

  const _FocusableSearchTrigger({
    required this.focusNode,
    required this.query,
    required this.hintText,
    required this.isWide,
    required this.onActivate,
    this.onClear,
  });

  @override
  State<_FocusableSearchTrigger> createState() =>
      _FocusableSearchTriggerState();
}

class _FocusableSearchTriggerState extends State<_FocusableSearchTrigger> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final hasQuery = widget.query.trim().isNotEmpty;

    return Row(
      children: [
        Expanded(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              focusNode: widget.focusNode,
              onTap: widget.onActivate,
              borderRadius: BorderRadius.circular(14),
              onFocusChange: (focused) {
                if (_focused != focused) setState(() => _focused = focused);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: _focused
                      ? AppColors.surfaceHighlight
                      : AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _focused ? AppColors.cyan : AppColors.border,
                    width: _focused ? 2.0 : 1.0,
                  ),
                  boxShadow: _focused
                      ? [
                          BoxShadow(
                            color: AppColors.cyan.withAlpha(64),
                            blurRadius: 14,
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: _focused
                          ? AppColors.cyan
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        hasQuery ? widget.query : widget.hintText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: hasQuery
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    if (_focused && widget.isWide) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.cyanSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Press OK to type',
                          style: TextStyle(
                            color: AppColors.cyan,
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
        ),
        if (widget.onClear != null) ...[
          const SizedBox(width: 8),
          _HeaderIconButton(
            tooltip: 'Clear search',
            icon: Icons.close_rounded,
            onPressed: widget.onClear,
          ),
        ],
      ],
    );
  }
}
