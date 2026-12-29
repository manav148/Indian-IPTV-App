class StreamSource {
  final String name;
  final String streamUrl;

  const StreamSource({
    required this.name,
    required this.streamUrl,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StreamSource &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          streamUrl == other.streamUrl;

  @override
  int get hashCode => Object.hash(name, streamUrl);
}
