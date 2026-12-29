import 'package:flutter_test/flutter_test.dart';
import 'package:ip_tv/provider/channels_provider.dart';

void main() {
  group('ChannelsProvider M3U parsing & clubbing', () {
    test('clubs similar channels across SD/HD and multiple servers', () {
      const sampleM3U = '''
#EXTM3U
#EXTINF:-1 tvg-id="AajTak.in@SD",Aaj Tak (576p)
https://server1.tangotv.in/aajtak/index.m3u8
#EXTINF:-1 tvg-id="AajTak.in@HD",Aaj Tak HD (1080p)
https://live.amagi.tv/aajtak-hd/playlist.m3u8
#EXTINF:-1 tvg-id="AajTak.in@SD",Aaj Tak (720p) [Geo-blocked]
https://geo.example.com/aajtak/master.m3u8
#EXTINF:-1 tvg-id="AajTak.in@HD",Aaj Tak HD (1080p)
https://live.amagi.tv/aajtak-hd/playlist.m3u8
#EXTINF:-1 tvg-id="9XTashan.in@SD",9X Tashan (576p)
#EXTVLCOPT:http-user-agent=CustomUA/1.0
#EXTVLCOPT:http-referrer=https://example.in/
https://fta.ektv.in/live/178/master.m3u8
#EXTINF:-1 tvg-id="9XTashan.in@SD",9X Tashan (1080p)
https://wiselp.wiseplayout.com/9X_Tashan/master.m3u8
''';

      final channels = ChannelsProvider.parseAndGroupM3U(
        sampleM3U,
        sourceCategory: 'Indian TV',
      );

      expect(channels.length, 2);

      final tashan = channels.firstWhere((c) => c.name == '9X Tashan');
      expect(tashan.streamCount, 2);
      // 1080p stream should be sorted before 576p stream.
      expect(tashan.streams.first.resolution, '1080p');
      expect(tashan.streams.first.hostLabel, 'wiseplayout.com');
      expect(tashan.streams.last.httpHeaders['User-Agent'], 'CustomUA/1.0');
      expect(tashan.streams.last.httpHeaders['Referer'], 'https://example.in/');

      final aajTak = channels.firstWhere((c) => c.name == 'Aaj Tak');
      // Duplicate URL should be deduplicated (4 entries -> 3 unique URLs).
      expect(aajTak.streamCount, 3);
      // Best non-geo-blocked HD stream first, geo-blocked stream last.
      expect(aajTak.streams.first.resolution, '1080p');
      expect(aajTak.streams.first.isGeoBlocked, isFalse);
      expect(aajTak.streams.last.isGeoBlocked, isTrue);
    });

    test('handles commas inside quoted #EXTINF attributes', () {
      const sampleM3U = '''
#EXTM3U
#EXTINF:-1 tvg-id="ESPN.us@HD" tvg-logo="https://i.imgur.com/espn.png" http-user-agent="Mozilla/5.0 (KHTML, like Gecko) Chrome/145.0" group-title="Sports",ESPN (United States) HD (1080p)
https://cdn.espn.example.com/live/master.m3u8
''';

      final channels = ChannelsProvider.parseAndGroupM3U(
        sampleM3U,
        sourceCategory: 'Sports',
      );

      expect(channels.length, 1);
      final espn = channels.first;
      expect(espn.name, 'ESPN HD');
      expect(espn.logoUrl, 'https://i.imgur.com/espn.png');
      expect(espn.groupTitle, 'Sports');
      expect(
        espn.primaryStream.httpHeaders['User-Agent'],
        'Mozilla/5.0 (KHTML, like Gecko) Chrome/145.0',
      );
    });

    test('search ranks exact and prefix matches higher and supports filters',
        () {
      const sampleM3U = '''
#EXTM3U
#EXTINF:-1 tvg-id="StarSports1.in@HD",Star Sports 1 HD (1080p)
https://s1.amagi.tv/ss1/master.m3u8
#EXTINF:-1 tvg-id="StarSports1.in@SD",Star Sports 1 (576p)
https://s2.tangotv.in/ss1/index.m3u8
#EXTINF:-1 tvg-id="AllStarNews.in@SD",All Star News (576p)
https://s3.tangotv.in/asn/index.m3u8
''';

      final provider = ChannelsProvider();
      provider.channels = ChannelsProvider.parseAndGroupM3U(sampleM3U);

      final searchResults = provider.filterChannels('star');
      expect(searchResults.length, 2);
      // Prefix match "Star Sports 1" should rank above "All Star News".
      expect(searchResults.first.name, 'Star Sports 1');

      final hdOnly = provider.filterChannels('', filter: ChannelFilter.hd);
      expect(hdOnly.length, 1);
      expect(hdOnly.first.name, 'Star Sports 1');

      final multiOnly =
          provider.filterChannels('', filter: ChannelFilter.multiStream);
      expect(multiOnly.length, 1);
      expect(multiOnly.first.name, 'Star Sports 1');
    });

    test('tracks preferred stream selection per channel', () {
      const sampleM3U = '''
#EXTM3U
#EXTINF:-1 tvg-id="WION.in@HD",WION (1080p)
https://cdn1.example.com/wion/1080.m3u8
#EXTINF:-1 tvg-id="WION.in@SD",WION (576p)
https://cdn2.example.com/wion/576.m3u8
''';

      final provider = ChannelsProvider();
      provider.channels = ChannelsProvider.parseAndGroupM3U(sampleM3U);
      final wion = provider.channels.first;

      expect(provider.getSelectedStreamIndex(wion), 0);
      provider.setPreferredStream(wion.id, wion.streams[1].streamUrl);
      expect(provider.getSelectedStreamIndex(wion), 1);
      expect(provider.getSelectedStream(wion).resolution, '576p');
    });
  });
}
