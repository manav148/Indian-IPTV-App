import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../model/channel.dart';
import '../model/channel_stream.dart';
import '../model/stream_source.dart';

enum ChannelFilter {
  all,
  hd,
  multiStream,
  favorites,
}

enum ChannelSort {
  alphabetical,
  mostStreams,
  hdFirst,
}

class _RawEntry {
  final String rawName;
  final String? tvgId;
  final String? logoUrl;
  final String? groupTitle;
  final String streamUrl;
  final Map<String, String> httpHeaders;
  final String? sourceCategory;
  final int originalIndex;

  const _RawEntry({
    required this.rawName,
    this.tvgId,
    this.logoUrl,
    this.groupTitle,
    required this.streamUrl,
    required this.httpHeaders,
    this.sourceCategory,
    required this.originalIndex,
  });
}

class _ChannelAccumulator {
  final String key;
  final List<_RawEntry> entries = [];
  final Set<String> seenUrls = {};

  _ChannelAccumulator(this.key);

  void add(_RawEntry entry) {
    if (seenUrls.add(entry.streamUrl)) {
      entries.add(entry);
    }
  }
}

class ChannelsProvider with ChangeNotifier {
  static const String streamsCatalogUrl =
      'https://raw.githubusercontent.com/kananinirav/Indian-IPTV-App/refs/heads/master/data/streams.csv';

  static const List<StreamSource> defaultStreamSources = [
    StreamSource(
      name: 'Indian TV',
      streamUrl:
          'https://raw.githubusercontent.com/iptv-org/iptv/refs/heads/master/streams/in.m3u',
    ),
    StreamSource(
      name: 'Sports',
      streamUrl: 'https://iptv-org.github.io/iptv/categories/sports.m3u',
    ),
  ];

  static final RegExp _attributeRegex = RegExp(r'([a-zA-Z0-9_-]+)="([^"]*)"');
  static final RegExp _resolutionRegex =
      RegExp(r'\((\d{3,4}[pi])\)', caseSensitive: false);
  static final RegExp _geoBlockedRegex =
      RegExp(r'\[Geo-blocked\]', caseSensitive: false);
  static final RegExp _not247Regex =
      RegExp(r'\[Not 24/7\]', caseSensitive: false);
  static final RegExp _bracketsAndParensRegex =
      RegExp(r'\s*(\([^)]*\)|\[[^\]]*\])');
  static final RegExp _trailingQualityRegex =
      RegExp(r'(?:\s+(?:FHD|UHD|HD|SD|4K))+$', caseSensitive: false);
  static final RegExp _trailingSdRegex =
      RegExp(r'\s+SD$', caseSensitive: false);
  static final RegExp _trailingHdRegex =
      RegExp(r'\s+(?:FHD|UHD|HD)$', caseSensitive: false);
  static final RegExp _nonAlnumSpaceRegex = RegExp(r'[^a-z0-9\s]');
  static final RegExp _multiSpaceRegex = RegExp(r'\s+');
  static final RegExp _ipv4Regex = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');

  static const Set<String> _twoPartTlds = {
    'co.in',
    'net.in',
    'org.in',
    'co.uk',
    'org.uk',
    'com.au',
    'com.br',
    'com.mx',
    'com.ar',
    'com.tr',
  };

  final Map<String, List<_RawEntry>> _rawCacheBySourceUrl = {};
  final Map<String, List<Channel>> _channelsCacheBySourceUrl = {};
  final Map<String, String> _preferredStreamUrlByChannelId = {};
  final Set<String> _favoriteChannelIds = {};

  List<Channel> channels = [];
  List<Channel> filteredChannels = [];

  Set<String> get favoriteChannelIds => Set.unmodifiable(_favoriteChannelIds);

  bool isFavorite(String channelId) => _favoriteChannelIds.contains(channelId);

  void toggleFavorite(String channelId) {
    if (!_favoriteChannelIds.add(channelId)) {
      _favoriteChannelIds.remove(channelId);
    }
    notifyListeners();
  }

  String? getPreferredStreamUrl(String channelId) =>
      _preferredStreamUrlByChannelId[channelId];

  void setPreferredStream(String channelId, String streamUrl) {
    _preferredStreamUrlByChannelId[channelId] = streamUrl;
    notifyListeners();
  }

  int getSelectedStreamIndex(Channel channel) {
    return channel.indexForStreamUrl(_preferredStreamUrlByChannelId[channel.id]);
  }

  ChannelStream getSelectedStream(Channel channel) {
    return channel.streamForUrl(_preferredStreamUrlByChannelId[channel.id]);
  }

  void clearCache() {
    _rawCacheBySourceUrl.clear();
    _channelsCacheBySourceUrl.clear();
  }

  Future<List<StreamSource>> fetchStreamSources() async {
    try {
      final response = await http
          .get(Uri.parse(streamsCatalogUrl))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        return List<StreamSource>.from(defaultStreamSources);
      }

      final parsed = parseStreamSourcesCsv(response.body);
      return parsed.isNotEmpty
          ? parsed
          : List<StreamSource>.from(defaultStreamSources);
    } catch (_) {
      return List<StreamSource>.from(defaultStreamSources);
    }
  }

  static List<StreamSource> parseStreamSourcesCsv(String csvBody) {
    final sources = <StreamSource>[];
    final lines = csvBody.split('\n');

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.toLowerCase().startsWith('name,')) {
        continue;
      }

      final commaIndex = trimmed.indexOf(',');
      if (commaIndex == -1) continue;

      final name = trimmed.substring(0, commaIndex).trim();
      final streamUrl = trimmed.substring(commaIndex + 1).trim();
      if (name.isNotEmpty && streamUrl.isNotEmpty) {
        sources.add(StreamSource(name: name, streamUrl: streamUrl));
      }
    }

    return sources;
  }

  Future<List<Channel>> fetchM3UFile(
    String sourceUrl, {
    String? sourceCategory,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _channelsCacheBySourceUrl.containsKey(sourceUrl)) {
      channels = List<Channel>.from(_channelsCacheBySourceUrl[sourceUrl]!);
      filteredChannels = List<Channel>.from(channels);
      return channels;
    }

    final rawEntries = await _fetchRawEntries(
      sourceUrl,
      sourceCategory: sourceCategory,
      forceRefresh: forceRefresh,
    );

    final grouped = _groupRawEntries(rawEntries);
    _channelsCacheBySourceUrl[sourceUrl] = grouped;
    channels = List<Channel>.from(grouped);
    filteredChannels = List<Channel>.from(grouped);
    notifyListeners();
    return channels;
  }

  Future<List<Channel>> fetchAllSources(
    List<StreamSource> sources, {
    bool forceRefresh = false,
  }) async {
    final results = await Future.wait(
      sources.map(
        (source) async {
          try {
            return await _fetchRawEntries(
              source.streamUrl,
              sourceCategory: source.name,
              forceRefresh: forceRefresh,
            );
          } catch (_) {
            return <_RawEntry>[];
          }
        },
      ),
    );

    final combinedRaw = <_RawEntry>[];
    var runningIndex = 0;
    for (final entries in results) {
      for (final entry in entries) {
        combinedRaw.add(_RawEntry(
          rawName: entry.rawName,
          tvgId: entry.tvgId,
          logoUrl: entry.logoUrl,
          groupTitle: entry.groupTitle,
          streamUrl: entry.streamUrl,
          httpHeaders: entry.httpHeaders,
          sourceCategory: entry.sourceCategory,
          originalIndex: runningIndex++,
        ));
      }
    }

    if (combinedRaw.isEmpty && sources.isNotEmpty) {
      throw Exception('Failed to load stream playlists');
    }

    final grouped = _groupRawEntries(combinedRaw);
    channels = List<Channel>.from(grouped);
    filteredChannels = List<Channel>.from(grouped);
    notifyListeners();
    return channels;
  }

  Future<List<_RawEntry>> _fetchRawEntries(
    String sourceUrl, {
    String? sourceCategory,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _rawCacheBySourceUrl.containsKey(sourceUrl)) {
      return _rawCacheBySourceUrl[sourceUrl]!;
    }

    final response = await http
        .get(Uri.parse(sourceUrl))
        .timeout(const Duration(seconds: 25));
    if (response.statusCode != 200) {
      throw Exception('Failed to load M3U file (${response.statusCode})');
    }

    final parsed = _parseM3UContent(
      response.body,
      sourceCategory: sourceCategory,
    );
    _rawCacheBySourceUrl[sourceUrl] = parsed;
    return parsed;
  }

  /// Parses raw M3U text into clubbed [Channel] objects.
  static List<Channel> parseAndGroupM3U(
    String fileText, {
    String? sourceCategory,
  }) {
    final rawEntries =
        _parseM3UContent(fileText, sourceCategory: sourceCategory);
    return _groupRawEntries(rawEntries);
  }

  static List<_RawEntry> _parseM3UContent(
    String fileText, {
    String? sourceCategory,
  }) {
    final entries = <_RawEntry>[];
    final lines = fileText.split(RegExp(r'\r?\n'));

    String? pendingName;
    String? pendingTvgId;
    String? pendingLogo;
    String? pendingGroupTitle;
    Map<String, String> pendingHeaders = {};
    var index = 0;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#EXTINF:')) {
        final splitIndex = _findUnquotedCommaIndex(line);
        final headerPart =
            splitIndex == -1 ? line : line.substring(0, splitIndex);
        final titlePart =
            splitIndex == -1 ? '' : line.substring(splitIndex + 1).trim();

        final attrs = _extractAttributes(headerPart);
        pendingName = titlePart.isNotEmpty
            ? titlePart
            : (attrs['tvg-name']?.trim() ?? '');
        pendingTvgId = attrs['tvg-id']?.trim();
        final logoCandidate = attrs['tvg-logo']?.trim();
        pendingLogo = (logoCandidate != null && isValidUrl(logoCandidate))
            ? logoCandidate
            : null;
        final groupCandidate = attrs['group-title']?.trim();
        pendingGroupTitle =
            (groupCandidate != null && groupCandidate.isNotEmpty)
                ? groupCandidate
                : null;

        pendingHeaders = {};
        final attrUa = attrs['http-user-agent']?.trim();
        if (attrUa != null && attrUa.isNotEmpty) {
          pendingHeaders['User-Agent'] = attrUa;
        }
        final attrRef = attrs['http-referrer']?.trim();
        if (attrRef != null && attrRef.isNotEmpty) {
          pendingHeaders['Referer'] = attrRef;
        }
      } else if (line.startsWith('#EXTVLCOPT:')) {
        final opt = line.substring('#EXTVLCOPT:'.length).trim();
        final eqIndex = opt.indexOf('=');
        if (eqIndex > 0) {
          final key = opt.substring(0, eqIndex).trim().toLowerCase();
          final value = opt.substring(eqIndex + 1).trim();
          if (value.isNotEmpty) {
            if (key == 'http-user-agent') {
              pendingHeaders['User-Agent'] = value;
            } else if (key == 'http-referrer') {
              pendingHeaders['Referer'] = value;
            } else if (key == 'http-origin') {
              pendingHeaders['Origin'] = value;
            }
          }
        }
      } else if (!line.startsWith('#')) {
        if (pendingName != null && pendingName.isNotEmpty && isValidUrl(line)) {
          entries.add(_RawEntry(
            rawName: pendingName,
            tvgId: (pendingTvgId != null && pendingTvgId.isNotEmpty)
                ? pendingTvgId
                : null,
            logoUrl: pendingLogo,
            groupTitle: pendingGroupTitle,
            streamUrl: line,
            httpHeaders: Map<String, String>.unmodifiable(pendingHeaders),
            sourceCategory: sourceCategory,
            originalIndex: index++,
          ));
        }
        pendingName = null;
        pendingTvgId = null;
        pendingLogo = null;
        pendingGroupTitle = null;
        pendingHeaders = {};
      }
    }

    return entries;
  }

  static List<Channel> _groupRawEntries(List<_RawEntry> rawEntries) {
    final accumulators = <String, _ChannelAccumulator>{};
    final normalizedNameToIdKey = <String, String>{};

    // First pass: register all entries that have a tvg-id so name-only entries
    // can also merge into them.
    for (final entry in rawEntries) {
      final baseId = _extractBaseTvgId(entry.tvgId);
      final normalizedName = normalizeForGrouping(entry.rawName);
      if (baseId != null && baseId.isNotEmpty) {
        final key = 'id:${baseId.toLowerCase()}';
        if (normalizedName.isNotEmpty) {
          normalizedNameToIdKey.putIfAbsent(normalizedName, () => key);
        }
      }
    }

    // Second pass: club entries into groups.
    for (final entry in rawEntries) {
      final baseId = _extractBaseTvgId(entry.tvgId);
      final normalizedName = normalizeForGrouping(entry.rawName);
      String key;
      if (baseId != null && baseId.isNotEmpty) {
        key = 'id:${baseId.toLowerCase()}';
      } else if (normalizedName.isNotEmpty &&
          normalizedNameToIdKey.containsKey(normalizedName)) {
        key = normalizedNameToIdKey[normalizedName]!;
      } else if (normalizedName.isNotEmpty) {
        key = 'name:$normalizedName';
      } else {
        key = 'url:${entry.streamUrl}';
      }

      accumulators.putIfAbsent(key, () => _ChannelAccumulator(key)).add(entry);
    }

    final result = <Channel>[];
    for (final acc in accumulators.values) {
      if (acc.entries.isEmpty) continue;
      result.add(_buildChannel(acc));
    }

    result.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return result;
  }

  static Channel _buildChannel(_ChannelAccumulator acc) {
    final entries = acc.entries;
    final canonicalName = _pickCanonicalName(entries);

    String? logoUrl;
    String? groupTitle;
    final categories = <String>{};
    final aliases = <String>{};

    final indexedStreams = <(ChannelStream, int)>[];

    for (final entry in entries) {
      logoUrl ??= entry.logoUrl;
      groupTitle ??= entry.groupTitle;
      if (entry.sourceCategory != null && entry.sourceCategory!.isNotEmpty) {
        categories.add(entry.sourceCategory!);
      }
      aliases.add(entry.rawName);
      if (entry.tvgId != null && entry.tvgId!.isNotEmpty) {
        aliases.add(entry.tvgId!);
      }
      if (entry.groupTitle != null && entry.groupTitle!.isNotEmpty) {
        aliases.add(entry.groupTitle!);
      }

      final stream = _buildStream(entry, canonicalName);
      if (stream.hostLabel.isNotEmpty) {
        aliases.add(stream.hostLabel);
      }
      indexedStreams.add((stream, entry.originalIndex));
    }

    // Sort streams so best & most reliable option is #1.
    indexedStreams.sort((a, b) {
      final sa = a.$1;
      final sb = b.$1;

      final aRestricted = (sa.isGeoBlocked ? 2 : 0) + (sa.isNot247 ? 1 : 0);
      final bRestricted = (sb.isGeoBlocked ? 2 : 0) + (sb.isNot247 ? 1 : 0);
      if (aRestricted != bRestricted) {
        return aRestricted.compareTo(bRestricted);
      }

      if (sa.resolutionRank != sb.resolutionRank) {
        return sb.resolutionRank.compareTo(sa.resolutionRank);
      }

      if (sa.isHd != sb.isHd) {
        return sa.isHd ? -1 : 1;
      }

      return a.$2.compareTo(b.$2);
    });

    return Channel(
      id: acc.key,
      name: canonicalName,
      logoUrl: logoUrl,
      groupTitle: groupTitle,
      categories: categories.toList()..sort(),
      streams: indexedStreams.map((pair) => pair.$1).toList(),
      searchAliases: aliases.toList(),
    );
  }

  static ChannelStream _buildStream(_RawEntry entry, String canonicalName) {
    final rawName = entry.rawName;
    final isGeoBlocked = _geoBlockedRegex.hasMatch(rawName);
    final isNot247 = _not247Regex.hasMatch(rawName);

    final resMatch = _resolutionRegex.firstMatch(rawName);
    String? resolution = resMatch?.group(1);
    var resolutionRank = 0;
    if (resolution != null) {
      final digits = RegExp(r'\d+').firstMatch(resolution)?.group(0);
      resolutionRank = int.tryParse(digits ?? '') ?? 0;
    }

    final tvgVariant = _extractTvgVariant(entry.tvgId);
    final upperClean = stripMetadataTags(rawName).toUpperCase();
    final is4k = resolutionRank >= 2160 ||
        RegExp(r'\b(4K|UHD)\b').hasMatch(upperClean);
    if (is4k && resolutionRank < 2160) {
      resolutionRank = 2160;
    }

    String? qualityBadge;
    if (is4k) {
      qualityBadge = '4K';
    } else if (tvgVariant?.toUpperCase() == 'HD' ||
        resolutionRank >= 720 ||
        RegExp(r'\b(HD|FHD)\b').hasMatch(upperClean)) {
      qualityBadge = 'HD';
    } else if (tvgVariant?.toUpperCase() == 'SD' ||
        resolutionRank > 0 ||
        RegExp(r'\bSD\b').hasMatch(upperClean)) {
      qualityBadge = 'SD';
    }

    String? variantLabel;
    if (tvgVariant != null && tvgVariant.isNotEmpty) {
      final upperVar = tvgVariant.toUpperCase();
      if (upperVar != 'SD' && upperVar != 'HD') {
        variantLabel = tvgVariant;
      } else {
        variantLabel = upperVar;
      }
    } else {
      final stripped = stripMetadataTags(rawName);
      if (stripped.toLowerCase() != canonicalName.toLowerCase() &&
          stripped.toLowerCase().startsWith(canonicalName.toLowerCase())) {
        final suffix = stripped.substring(canonicalName.length).trim();
        if (suffix.isNotEmpty) {
          variantLabel = suffix;
        }
      }
    }

    return ChannelStream(
      rawName: rawName,
      streamUrl: entry.streamUrl,
      resolution: resolution,
      resolutionRank: resolutionRank,
      qualityBadge: qualityBadge,
      variantLabel: variantLabel,
      hostLabel: extractHostLabel(entry.streamUrl),
      isGeoBlocked: isGeoBlocked,
      isNot247: isNot247,
      httpHeaders: entry.httpHeaders,
      sourceCategory: entry.sourceCategory,
    );
  }

  static String _pickCanonicalName(List<_RawEntry> entries) {
    final cleanedNames = entries
        .map((e) => stripMetadataTags(e.rawName))
        .where((name) => name.isNotEmpty)
        .toList();

    if (cleanedNames.isEmpty) {
      return entries.first.rawName;
    }

    // Check if the group mixes HD/SD or multiple variants.
    final hasNonHd = cleanedNames.any(
      (name) => !_trailingHdRegex.hasMatch(name),
    );

    final candidates = <String>[];
    for (final name in cleanedNames) {
      var candidate = name.replaceAll(_trailingSdRegex, '').trim();
      if (hasNonHd) {
        candidate = candidate.replaceAll(_trailingHdRegex, '').trim();
      }
      if (candidate.isNotEmpty) {
        candidates.add(candidate);
      }
    }

    if (candidates.isEmpty) {
      return cleanedNames.first;
    }

    // Prefer the shortest clean canonical name (e.g., "Aaj Tak" over "Aaj Tak HD",
    // "Eurosport 1" over "Eurosport 1 Germany").
    candidates.sort((a, b) {
      final lenDiff = a.length.compareTo(b.length);
      if (lenDiff != 0) return lenDiff;
      return a.compareTo(b);
    });
    return candidates.first;
  }

  static String stripMetadataTags(String rawName) {
    return rawName
        .replaceAll(_bracketsAndParensRegex, '')
        .replaceAll(_multiSpaceRegex, ' ')
        .trim();
  }

  static String normalizeForGrouping(String rawName) {
    final stripped = stripMetadataTags(rawName)
        .replaceAll(_trailingQualityRegex, '')
        .toLowerCase()
        .replaceAll(_nonAlnumSpaceRegex, ' ')
        .replaceAll(_multiSpaceRegex, ' ')
        .trim();
    return stripped;
  }

  static String? _extractBaseTvgId(String? tvgId) {
    if (tvgId == null || tvgId.isEmpty) return null;
    final atIndex = tvgId.indexOf('@');
    final base = atIndex == -1 ? tvgId : tvgId.substring(0, atIndex);
    final trimmed = base.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String? _extractTvgVariant(String? tvgId) {
    if (tvgId == null || tvgId.isEmpty) return null;
    final atIndex = tvgId.indexOf('@');
    if (atIndex == -1 || atIndex == tvgId.length - 1) return null;
    final variant = tvgId.substring(atIndex + 1).trim();
    return variant.isEmpty ? null : variant;
  }

  static int _findUnquotedCommaIndex(String line) {
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        inQuotes = !inQuotes;
      } else if (ch == ',' && !inQuotes) {
        return i;
      }
    }
    return -1;
  }

  static Map<String, String> _extractAttributes(String headerPart) {
    final map = <String, String>{};
    for (final match in _attributeRegex.allMatches(headerPart)) {
      final key = match.group(1);
      final value = match.group(2);
      if (key != null && value != null) {
        map[key.toLowerCase()] = value;
      }
    }
    return map;
  }

  static String extractHostLabel(String url) {
    final uri = Uri.tryParse(url);
    final host = uri?.host.toLowerCase() ?? '';
    if (host.isEmpty) return '';
    if (_ipv4Regex.hasMatch(host)) return host;

    final cleaned = host.startsWith('www.') ? host.substring(4) : host;
    final parts = cleaned.split('.');
    if (parts.length <= 2) return cleaned;

    final lastTwo = '${parts[parts.length - 2]}.${parts[parts.length - 1]}';
    if (_twoPartTlds.contains(lastTwo) && parts.length >= 3) {
      return '${parts[parts.length - 3]}.$lastTwo';
    }
    return lastTwo;
  }

  static bool isValidUrl(String url) {
    return url.startsWith('https://') || url.startsWith('http://');
  }

  List<Channel> filterChannels(
    String query, {
    ChannelFilter filter = ChannelFilter.all,
    ChannelSort sort = ChannelSort.alphabetical,
  }) {
    final trimmedQuery = query.trim().toLowerCase();
    final tokens = trimmedQuery.isEmpty
        ? const <String>[]
        : trimmedQuery.split(_multiSpaceRegex);

    final scored = <(Channel, int)>[];

    for (final channel in channels) {
      if (!_matchesFilter(channel, filter)) continue;

      if (tokens.isEmpty) {
        scored.add((channel, 0));
        continue;
      }

      final score = _computeSearchScore(channel, trimmedQuery, tokens);
      if (score > 0) {
        scored.add((channel, score));
      }
    }

    scored.sort((a, b) {
      if (tokens.isNotEmpty && a.$2 != b.$2) {
        return b.$2.compareTo(a.$2);
      }
      return _compareChannels(a.$1, b.$1, sort);
    });

    filteredChannels = scored.map((pair) => pair.$1).toList();
    return filteredChannels;
  }

  bool _matchesFilter(Channel channel, ChannelFilter filter) {
    switch (filter) {
      case ChannelFilter.all:
        return true;
      case ChannelFilter.hd:
        return channel.hasHd;
      case ChannelFilter.multiStream:
        return channel.hasMultipleStreams;
      case ChannelFilter.favorites:
        return _favoriteChannelIds.contains(channel.id);
    }
  }

  int _computeSearchScore(
    Channel channel,
    String fullQuery,
    List<String> tokens,
  ) {
    final lowerName = channel.name.toLowerCase();
    final searchableBuffer = StringBuffer(lowerName);
    if (channel.groupTitle != null) {
      searchableBuffer
        ..write(' ')
        ..write(channel.groupTitle!.toLowerCase());
    }
    for (final category in channel.categories) {
      searchableBuffer
        ..write(' ')
        ..write(category.toLowerCase());
    }
    for (final alias in channel.searchAliases) {
      searchableBuffer
        ..write(' ')
        ..write(alias.toLowerCase());
    }
    for (final stream in channel.streams) {
      if (stream.resolution != null) {
        searchableBuffer
          ..write(' ')
          ..write(stream.resolution!.toLowerCase());
      }
      if (stream.qualityBadge != null) {
        searchableBuffer
          ..write(' ')
          ..write(stream.qualityBadge!.toLowerCase());
      }
      if (stream.variantLabel != null) {
        searchableBuffer
          ..write(' ')
          ..write(stream.variantLabel!.toLowerCase());
      }
    }

    final haystack = searchableBuffer.toString();
    for (final token in tokens) {
      if (!haystack.contains(token)) {
        return 0;
      }
    }

    if (lowerName == fullQuery) return 100;
    if (lowerName.startsWith(fullQuery)) return 80;
    final words = lowerName.split(_multiSpaceRegex);
    if (words.any((word) => word.startsWith(fullQuery))) return 65;
    if (lowerName.contains(fullQuery)) return 50;
    if (tokens.every((token) => lowerName.contains(token))) return 35;
    return 15;
  }

  int _compareChannels(Channel a, Channel b, ChannelSort sort) {
    switch (sort) {
      case ChannelSort.alphabetical:
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      case ChannelSort.mostStreams:
        final countDiff = b.streamCount.compareTo(a.streamCount);
        if (countDiff != 0) return countDiff;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      case ChannelSort.hdFirst:
        final rankDiff = b.bestResolutionRank.compareTo(a.bestResolutionRank);
        if (rankDiff != 0) return rankDiff;
        final countDiff = b.streamCount.compareTo(a.streamCount);
        if (countDiff != 0) return countDiff;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    }
  }
}
