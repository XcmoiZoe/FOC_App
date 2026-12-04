import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../theme.dart';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {

  GoogleMapController? mapController;

  Set<Marker> markers = {};
  bool isLoadingLocations = true;
  String appVersion = '';

  final String apiUrl =
      "https://54.255.150.15/mobile-api/location";

  @override
  void initState() {
    super.initState();
    loadLocations();
    PackageInfo.fromPlatform().then((i) {
      if (mounted) setState(() => appVersion = i.version);
    }).catchError((_) {});
  }

  Future<void> loadLocations() async {
    try {
      debugPrint("Loading locations...");

      final response = await http.get(
        Uri.parse(apiUrl),
        headers: {
          "Accept": "application/json",
        },
      );

      debugPrint("Location API status: ${response.statusCode}");
      debugPrint("Location API response: ${response.body}");

      if (response.statusCode != 200) {
        debugPrint(
          "Location API failed with status ${response.statusCode}",
        );
        if (mounted) setState(() => isLoadingLocations = false);
        return;
      }

      final data = jsonDecode(response.body);

      if (data["success"] != true) {
        debugPrint(
          "Location API returned success=false: ${data["message"]}",
        );
        if (mounted) setState(() => isLoadingLocations = false);
        return;
      }

      final locations = data["locations"];

      if (locations is! List) {
        debugPrint("Invalid locations response");
        if (mounted) setState(() => isLoadingLocations = false);
        return;
      }

      final Set<Marker> newMarkers = {};

      for (final item in locations) {
        try {
          final latitude = double.tryParse(
            item["latitude"]?.toString() ?? "",
          );

          final longitude = double.tryParse(
            item["longitude"]?.toString() ?? "",
          );

          // Skip locations without valid coordinates
          if (latitude == null || longitude == null) {
            debugPrint(
              "Skipping location ${item["id"]}: invalid coordinates",
            );
            continue;
          }

          final locationName =
              item["location_name"]?.toString() ?? "WiFi Location";

          final branchName =
              item["branch_name"]?.toString() ?? "";

          final address =
              item["address"]?.toString() ?? "";

          final wifiSsid =
              item["wifi_ssid"]?.toString() ?? "";

          String snippet = address;

          if (branchName.isNotEmpty) {
            snippet = branchName;
          }

          if (address.isNotEmpty) {
            snippet = snippet.isEmpty
                ? address
                : "$snippet • $address";
          }

          if (wifiSsid.isNotEmpty) {
            snippet = snippet.isEmpty
                ? "WiFi: $wifiSsid"
                : "$snippet\nWiFi: $wifiSsid";
          }

          newMarkers.add(
            Marker(
              markerId: MarkerId(
                item["id"].toString(),
              ),
              position: LatLng(
                latitude,
                longitude,
              ),
              infoWindow: InfoWindow(
                title: locationName,
                snippet: snippet,
              ),
            ),
          );
        } catch (e) {
          debugPrint(
            "Error processing location: $e",
          );
        }
      }

      if (mounted) {
        setState(() {
          markers = newMarkers;
          isLoadingLocations = false;
        });
      }

      debugPrint(
        "Loaded ${newMarkers.length} locations",
      );
    } catch (e, stackTrace) {
      if (mounted) setState(() => isLoadingLocations = false);
      debugPrint(
        "LOAD LOCATIONS ERROR: $e",
      );
      debugPrint(
        stackTrace.toString(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final list = markers.toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: canPop
          ? AppBar(
              backgroundColor: AppColors.background,
              title: Text('About', style: GoogleFonts.poppins(fontWeight: FontWeight.w700)),
            )
          : null,
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.amber,
          onRefresh: loadLocations,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxl),
            children: [
              if (!canPop) ...[
                Text('About', style: GoogleFonts.poppins(fontSize: 24, fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpacing.lg),
              ],

              // Intro
              Container(
                padding: const EdgeInsets.all(AppSpacing.xl - 4),
                decoration: BoxDecoration(
                  gradient: AppColors.heroGradient,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Image.asset('assets/logo1.png', width: 96,
                        errorBuilder: (_, __, ___) => const Icon(Icons.wifi_rounded, size: 48)),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'YES! Free WiFi is a smart advertising platform where you earn points '
                      'by engaging with ads and redeem them for rewards.',
                      style: GoogleFonts.poppins(fontSize: 14, height: 1.5),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: const [
                        _Pill(Icons.visibility_rounded, 'Boost visibility'),
                        _Pill(Icons.stars_rounded, 'Earn rewards'),
                        _Pill(Icons.trending_up_rounded, 'Grow together'),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: AppSpacing.xl),
              Text('WiFi hotspots', style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.w700)),
              Text(
                isLoadingLocations ? 'Loading locations…' : '${list.length} locations near you',
                style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: AppSpacing.md),

              // Map
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: SizedBox(
                  height: 260,
                  child: kIsWeb
                      ? Container(
                          color: AppColors.surface,
                          child: const Center(child: Icon(Icons.map_rounded, size: 64, color: AppColors.textMuted)),
                        )
                      : GoogleMap(
                          initialCameraPosition: const CameraPosition(target: LatLng(14.5995, 120.9842), zoom: 12),
                          markers: markers,
                          myLocationEnabled: true,
                          myLocationButtonEnabled: true,
                          zoomControlsEnabled: false,
                          onMapCreated: (controller) => mapController = controller,
                        ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // List
              if (isLoadingLocations)
                ...List.generate(3, (_) => const _SkeletonRow())
              else if (list.isEmpty)
                Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.location_off_rounded, size: 40, color: AppColors.textMuted),
                      const SizedBox(height: AppSpacing.sm),
                      Text('No hotspots found', style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                      Text('Pull down to try again.',
                          style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 12)),
                    ],
                  ),
                )
              else
                ...list.map((marker) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: Material(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          onTap: () => mapController?.animateCamera(
                            CameraUpdate.newLatLngZoom(marker.position, 16),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.md + 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(AppSpacing.sm),
                                  decoration: BoxDecoration(
                                    color: AppColors.amber.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(AppRadius.sm),
                                  ),
                                  child: const Icon(Icons.wifi_rounded, color: AppColors.amber, size: 20),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(marker.infoWindow.title ?? '',
                                          style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 14)),
                                      if ((marker.infoWindow.snippet ?? '').isNotEmpty)
                                        Text(marker.infoWindow.snippet!,
                                            style: GoogleFonts.poppins(
                                                color: AppColors.textSecondary, fontSize: 12, height: 1.4)),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.near_me_rounded, color: AppColors.textMuted, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )),

              const SizedBox(height: AppSpacing.xl),
              Center(
                child: Text(
                  appVersion.isEmpty ? '' : 'Version $appVersion',
                  style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Pill(this.icon, this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: AppColors.amberSoft),
        const SizedBox(width: 6),
        Text(label, style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
    );
  }
}
