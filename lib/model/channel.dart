import 'channel_stream.dart';

class Channel {
  final String id;
  final String name;
  final String? logoUrl;
  final String? groupTitle;
  final List<String> categories;
  final List<ChannelStream> streams;
  final List<String> searchAliases;

  const Channel({
    required this.id,
    required this.name,
    this.logoUrl,
    this.groupTitle,
    this.categories = const [],
    required this.streams,
    this.searchAliases = const [],
  });

  ChannelStream get primaryStream => streams.first;

  int get streamCount => streams.length;

  bool get hasMultipleStreams => streams.length > 1;

  bool get hasHd => streams.any((stream) => stream.isHd);

  int get bestResolutionRank {
    var best = 0;
    for (final stream in streams) {
      if (stream.resolutionRank > best) {
        best = stream.resolutionRank;
      }
    }
    return best;
  }

  String? get bestQualityLabel {
    ChannelStream? best;
    for (final stream in streams) {
      if (best == null || stream.resolutionRank > best.resolutionRank) {
        best = stream;
      }
    }
    if (best == null) return null;
    if (best.resolution != null && best.resolution!.isNotEmpty) {
      return best.resolution;
    }
    return best.qualityBadge;
  }

  /// Returns the index of the stream matching [preferredUrl], or 0 if not found.
  int indexForStreamUrl(String? preferredUrl) {
    if (preferredUrl == null || preferredUrl.isEmpty) return 0;
    final index = streams.indexWhere((s) => s.streamUrl == preferredUrl);
    return index >= 0 ? index : 0;
  }

  /// Returns the preferred stream for this channel, defaulting to [primaryStream].
  ChannelStream streamForUrl(String? preferredUrl) {
    return streams[indexForStreamUrl(preferredUrl)];
  }
}
