import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/app_config_service.dart';
import '../../theme.dart';

/// Opens a link from App Settings in the browser; ignores empty or bad links.
Future<void> openConfigLink(String url) async {
  final uri = Uri.tryParse(AppConfigService.resolveUrl(url.trim()));
  if (uri == null || !uri.hasScheme) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// An image from App Settings: "asset:..." = built into the app, else a link.
class ConfigImage extends StatelessWidget {
  final String url;
  final BoxFit fit;
  const ConfigImage(this.url, {super.key, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    if (url.startsWith('asset:')) {
      return Image.asset(url.substring(6), width: double.infinity, fit: fit);
    }
    return Image.network(
      AppConfigService.resolveUrl(url),
      width: double.infinity,
      fit: fit,
      loadingBuilder: (_, child, progress) => progress == null
          ? child
          : Container(color: AppColors.surface, child: const Center(child: CircularProgressIndicator(strokeWidth: 2))),
      errorBuilder: (_, __, ___) => Container(color: AppColors.surface),
    );
  }
}

/// Home banners from App Settings. One banner = a still image; several take
/// turns every [rotateSeconds]. Nothing at all when there are no banners.
class PromoBannerCarousel extends StatefulWidget {
  final List<AppBanner> banners;
  final int rotateSeconds;
  const PromoBannerCarousel({super.key, required this.banners, required this.rotateSeconds});

  @override
  State<PromoBannerCarousel> createState() => _PromoBannerCarouselState();
}

class _PromoBannerCarouselState extends State<PromoBannerCarousel> {
  final PageController _pages = PageController();
  Timer? _timer;
  int _index = 0;

  // Same shape as the banner the app had built in (2185 x 720)
  static const double _aspect = 2185 / 720;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(PromoBannerCarousel old) {
    super.didUpdateWidget(old);
    if (old.banners.length != widget.banners.length || old.rotateSeconds != widget.rotateSeconds) {
      _index = 0;
      if (_pages.hasClients) _pages.jumpToPage(0);
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.banners.length < 2) return;
    _timer = Timer.periodic(Duration(seconds: widget.rotateSeconds), (_) {
      if (!mounted || !_pages.hasClients) return;
      final next = (_index + 1) % widget.banners.length;
      _pages.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banners = widget.banners;
    if (banners.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: AspectRatio(
              aspectRatio: _aspect,
              child: PageView.builder(
                controller: _pages,
                itemCount: banners.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) {
                  final b = banners[i];
                  return GestureDetector(
                    onTap: b.linkUrl.isEmpty ? null : () => openConfigLink(b.linkUrl),
                    child: ConfigImage(b.imageUrl),
                  );
                },
              ),
            ),
          ),
          if (banners.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < banners.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _index ? AppColors.amber : Colors.white38,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Announcement shown as a strip at the top of Home (style "strip").
class AnnouncementStrip extends StatelessWidget {
  final AppAnnouncement announcement;
  const AnnouncementStrip({super.key, required this.announcement});

  @override
  Widget build(BuildContext context) {
    final a = announcement;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: AppColors.amber.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: a.linkUrl.isEmpty ? null : () => openConfigLink(a.linkUrl),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.campaign_rounded, color: AppColors.amber, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (a.title.isNotEmpty)
                        Text(a.title, style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
                      if (a.message.isNotEmpty)
                        Text(a.message, style: GoogleFonts.poppins(fontSize: 12.5, height: 1.35, color: Colors.white70)),
                      if (a.linkUrl.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('${a.linkText} ›',
                              style: GoogleFonts.poppins(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.amber)),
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
}

/// Announcement popup (style "popup"): shown once per announcement; the
/// dashboard gives new words a new id, so changed text shows again.
Future<void> showAnnouncementPopupOnce(BuildContext context, AppAnnouncement a) async {
  const seenKey = 'announcement_seen_id';
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getString(seenKey) == a.id || !context.mounted) return;
  await prefs.setString(seenKey, a.id);
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.surfaceHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const Icon(Icons.campaign_rounded, color: AppColors.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(a.title.isEmpty ? 'Announcement' : a.title,
                style: GoogleFonts.poppins(fontWeight: FontWeight.w700, color: Colors.white)),
          ),
        ],
      ),
      content: a.message.isEmpty
          ? null
          : Text(a.message, style: GoogleFonts.poppins(color: Colors.white70, height: 1.4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text('Close', style: GoogleFonts.poppins(color: Colors.white70)),
        ),
        if (a.linkUrl.isNotEmpty)
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              openConfigLink(a.linkUrl);
            },
            child: Text(a.linkText),
          ),
      ],
    ),
  );
}
