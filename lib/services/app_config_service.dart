import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Settings set in the dashboard (App Settings) without a new app release:
/// Home banners and popup, Earn Points tiles, announcement, Market, texts and
/// feature switches. Read from /mobile-api/app-config each time the app opens.
///
/// The last answer is kept on the phone, so the app still looks right when the
/// server can't be reached. Before the first answer it shows what the app had
/// built in (the defaults below).
class AppConfigService {
  AppConfigService._();
  static final AppConfigService instance = AppConfigService._();

  static const String _url = 'https://54.255.150.15/mobile-api/app-config';
  static const String _cacheKey = 'app_config_cache';
  static const String _host = 'https://54.255.150.15';

  /// Current settings; widgets listen to this and rebuild when it changes.
  final ValueNotifier<AppConfig> config = ValueNotifier(AppConfig.defaults());

  Future<void>? _loading;

  /// Load the saved copy, then ask the server. Safe to call more than once.
  Future<void> load() => _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached != null && cached.isNotEmpty) {
        config.value = AppConfig.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint('App config cache error: $e');
    }

    try {
      final res = await http.get(Uri.parse(_url)).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return;
      final data = jsonDecode(res.body);
      if (data is! Map || data['success'] != true || data['config'] is! Map) return;
      final json = Map<String, dynamic>.from(data['config'] as Map);
      config.value = AppConfig.fromJson(json);
      await prefs?.setString(_cacheKey, jsonEncode(json));
    } catch (e) {
      debugPrint('App config fetch error: $e');
    }
  }

  /// "/uploads/x.png" -> full server address; "asset:..." and full links stay.
  static String resolveUrl(String url) {
    if (url.startsWith('/')) return '$_host$url';
    return url;
  }
}

String _s(dynamic v, [String fallback = '']) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? fallback : s;
}

class AppBanner {
  final String id;
  final String imageUrl; // "asset:assets/..." for the built-in image
  final String linkUrl;
  const AppBanner({required this.id, required this.imageUrl, required this.linkUrl});
}

class AppTile {
  final String key; // survey | watch_video | lucky_spin | invite_friend
  final String label;
  final String reward;
  final String state; // on | coming_soon
  const AppTile({required this.key, required this.label, required this.reward, required this.state});
  bool get comingSoon => state == 'coming_soon';
}

class AppAnnouncement {
  final String id;
  final String style; // popup | strip
  final String title;
  final String message;
  final String linkUrl;
  final String linkText;
  const AppAnnouncement({
    required this.id,
    required this.style,
    required this.title,
    required this.message,
    required this.linkUrl,
    required this.linkText,
  });
}

class AppConfig {
  final List<AppBanner> banners;
  final int bannerRotateSeconds;
  final AppBanner? popup;
  final List<AppTile> tiles;
  final AppAnnouncement? announcement;
  final Map<String, String> market;
  final Map<String, String> texts;
  final bool rewardsStoreComingSoon;
  /// Christmas decor (snow, lights, hat) in season; off only if the dashboard sets christmas_decor = false.
  final bool christmasDecor;

  const AppConfig({
    required this.banners,
    required this.bannerRotateSeconds,
    required this.popup,
    required this.tiles,
    required this.announcement,
    required this.market,
    required this.texts,
    required this.rewardsStoreComingSoon,
    this.christmasDecor = true,
  });

  static const String _promoLink = 'https://bingoplus.com/gc/bus?palcode=1976577944109010944';

  static const Map<String, String> _defaultMarket = {
    'title': 'Market',
    'subtitle': 'Shop partner deals with your YES points.',
    'store_name': 'YES Redeem Store',
    'store_text': 'Browse vouchers, load and partner products. The store opens in your browser.',
    'button_text': 'Open Store',
    'store_url': 'https://yesadssolution.com/yes-redeem',
  };

  static const Map<String, String> _defaultTexts = {
    'earn_title': 'Earn Points',
    'earn_subtitle': 'Complete tasks to grow your balance',
    'hotspots_title': 'Find WiFi Hotspots',
    'hotspots_hint': 'Tap the map to open the full hotspot map',
  };

  /// What the app showed before App Settings existed.
  factory AppConfig.defaults() => const AppConfig(
        banners: [AppBanner(id: 'home-banner', imageUrl: 'asset:assets/ads-section.png', linkUrl: _promoLink)],
        bannerRotateSeconds: 5,
        popup: AppBanner(id: 'popup', imageUrl: 'asset:assets/pop.gif', linkUrl: _promoLink),
        tiles: [
          AppTile(key: 'survey', label: 'Survey', reward: '+5 pts', state: 'on'),
          AppTile(key: 'watch_video', label: 'Watch Video', reward: '+0.20 pts', state: 'on'),
          AppTile(key: 'lucky_spin', label: 'Lucky Spin', reward: 'Up to +50 pts', state: 'on'),
          AppTile(key: 'invite_friend', label: 'Invite Friend', reward: 'Coming soon', state: 'coming_soon'),
        ],
        announcement: null,
        market: _defaultMarket,
        texts: _defaultTexts,
        rewardsStoreComingSoon: false,
      );

  factory AppConfig.fromJson(Map<String, dynamic> j) {
    final d = AppConfig.defaults();

    AppBanner? banner(dynamic b, String fallbackId) {
      if (b is! Map) return null;
      final img = _s(b['image_url']);
      if (img.isEmpty) return null;
      return AppBanner(id: _s(b['id'], fallbackId), imageUrl: img, linkUrl: _s(b['link_url']));
    }

    final banners = <AppBanner>[];
    if (j['banners'] is List) {
      var i = 0;
      for (final b in j['banners'] as List) {
        final x = banner(b, 'banner-${i++}');
        if (x != null) banners.add(x);
      }
    }

    const known = ['survey', 'watch_video', 'lucky_spin', 'invite_friend'];
    final tiles = <AppTile>[];
    final tilesSent = j['tiles'] is List;
    if (tilesSent) {
      for (final t in j['tiles'] as List) {
        if (t is! Map) continue;
        final key = _s(t['key']);
        final state = _s(t['state'], 'on');
        if (!known.contains(key) || state == 'off' || tiles.any((x) => x.key == key)) continue;
        final def = d.tiles.firstWhere((x) => x.key == key);
        tiles.add(AppTile(key: key, label: _s(t['label'], def.label), reward: _s(t['reward']), state: state));
      }
    }

    AppAnnouncement? announcement;
    final a = j['announcement'];
    if (a is Map && (_s(a['title']).isNotEmpty || _s(a['message']).isNotEmpty)) {
      announcement = AppAnnouncement(
        id: _s(a['id'], 'announcement'),
        style: _s(a['style'], 'popup'),
        title: _s(a['title']),
        message: _s(a['message']),
        linkUrl: _s(a['link_url']),
        linkText: _s(a['link_text'], 'Learn more'),
      );
    }

    Map<String, String> merge(dynamic m, Map<String, String> defs) => {
          for (final k in defs.keys) k: m is Map && m[k] != null ? m[k].toString().trim() : defs[k]!,
        };

    return AppConfig(
      banners: banners,
      bannerRotateSeconds: (j['banner_rotate_seconds'] as num?)?.toInt().clamp(2, 30) ?? d.bannerRotateSeconds,
      popup: banner(j['popup'], 'popup'),
      tiles: tilesSent ? tiles : d.tiles,
      announcement: announcement,
      market: merge(j['market'], _defaultMarket),
      texts: merge(j['texts'], _defaultTexts),
      rewardsStoreComingSoon: j['features'] is Map && (j['features'] as Map)['rewards_store_coming_soon'] == true,
      christmasDecor: !(j['features'] is Map && (j['features'] as Map)['christmas_decor'] == false),
    );
  }
}
