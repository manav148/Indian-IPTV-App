class ChannelStream {
  final String rawName;
  final String streamUrl;
  final String? resolution;
  final int resolutionRank;
  final String? qualityBadge;
  final String? variantLabel;
  final String hostLabel;
  final bool isGeoBlocked;
  final bool isNot247;
  final Map<String, String> httpHeaders;
  final String? sourceCategory;

  const ChannelStream({
    required this.rawName,
    required this.streamUrl,
    this.resolution,
    this.resolutionRank = 0,
    this.qualityBadge,
    this.variantLabel,
    required this.hostLabel,
    this.isGeoBlocked = false,
    this.isNot247 = false,
    this.httpHeaders = const {},
    this.sourceCategory,
  });

  bool get isHd =>
      resolutionRank >= 720 || qualityBadge == 'HD' || qualityBadge == '4K';

  bool get hasCustomHeaders => httpHeaders.isNotEmpty;

  String get qualityText {
    if (resolution != null && resolution!.isNotEmpty) {
      return resolution!;
    }
    if (qualityBadge != null && qualityBadge!.isNotEmpty) {
      return qualityBadge!;
    }
    return 'Auto';
  }

  /// Short label suitable for pills/subtitles, e.g. "1080p · wiseplayout.com"
  String get shortSummary {
    final parts = <String>[];
    if (resolution != null && resolution!.isNotEmpty) {
      parts.add(resolution!);
    } else if (qualityBadge != null && qualityBadge!.isNotEmpty) {
      parts.add(qualityBadge!);
    }
    if (variantLabel != null &&
        variantLabel!.isNotEmpty &&
        variantLabel != qualityBadge) {
      parts.add(variantLabel!);
    }
    if (hostLabel.isNotEmpty) {
      parts.add(hostLabel);
    }
    return parts.isEmpty ? 'Direct Stream' : parts.join(' · ');
  }
}
