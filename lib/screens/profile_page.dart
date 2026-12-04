import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:google_fonts/google_fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme.dart';
import '../widgets/home/points_card.dart';
import '../screens/login_page.dart';
import '../screens/about_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  String name = 'User';
  String memberCode = '';
  String email = '';
  String phone = '';
  String address = '';
  double totalPoints = 0;
  String appVersion = '';
  bool isLoading = true;
  bool hasError = false;

  @override
  void initState() {
    super.initState();
    loadProfile();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => appVersion = '${info.version} (${info.buildNumber})');
    }).catchError((_) {});
  }

  static double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  static String _str(dynamic v, [String fallback = '']) =>
      (v == null || v.toString().isEmpty) ? fallback : v.toString();

  Future<void> loadProfile() async {
    if (mounted) setState(() => hasError = false);
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      if (token == null || token.isEmpty) {
        if (!mounted) return;
        setState(() => isLoading = false);
        return;
      }

      final response = await http.post(
        Uri.parse('https://54.255.150.15/mobile-api/profile'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      );

      final data = jsonDecode(response.body);

      if (!mounted) return;
      if (data['success'] == true && data['user'] is Map) {
        final user = data['user'];
        setState(() {
          name = _str(user['name'], 'User');
          memberCode = _str(user['member_code']);
          email = _str(user['email']);
          phone = _str(user['phone']);
          address = _str(user['address']);
          totalPoints = _toDouble(user['total_points']);
          isLoading = false;
        });
      } else {
        setState(() {
          isLoading = false;
          hasError = true;
        });
      }
    } catch (e) {
      debugPrint('PROFILE ERROR: $e');
      if (!mounted) return;
      setState(() {
        isLoading = false;
        hasError = true;
      });
    }
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  Future<void> _confirmLogout() async {
    final shouldLogout = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.md, AppSpacing.xl, AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.outline, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: AppSpacing.xl),
              const Icon(Icons.logout_rounded, color: AppColors.loss, size: 36),
              const SizedBox(height: AppSpacing.md),
              Text('Log out?', style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppSpacing.xs),
              Text('You can log back in any time with your account.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 13)),
              const SizedBox(height: AppSpacing.xl),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: AppColors.outline),
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.loss,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
                      ),
                      child: const Text('Log out'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (shouldLogout == true) await logout();
  }

  void _copyMemberCode() {
    if (memberCode.isEmpty) return;
    Clipboard.setData(ClipboardData(text: memberCode));
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Member code copied')));
  }

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                color: AppColors.amber,
                onRefresh: loadProfile,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xxl),
                  children: [
                    Text('Profile', style: GoogleFonts.poppins(fontSize: 24, fontWeight: FontWeight.w700)),
                    const SizedBox(height: AppSpacing.lg),
                    if (hasError) ...[
                      _ErrorBanner(onRetry: () {
                        setState(() => isLoading = true);
                        loadProfile();
                      }),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    _buildHeader(),
                    const SizedBox(height: AppSpacing.xl),
                    _sectionLabel('Personal information'),
                    _Group(children: [
                      _InfoRow(icon: Icons.person_outline_rounded, title: 'Full name', value: name),
                      _InfoRow(icon: Icons.email_outlined, title: 'Email', value: email),
                      _InfoRow(icon: Icons.phone_outlined, title: 'Phone', value: phone),
                      _InfoRow(icon: Icons.location_on_outlined, title: 'Address', value: address),
                    ]),
                    const SizedBox(height: AppSpacing.xl),
                    _sectionLabel('More'),
                    _Group(children: [
                      _MenuRow(
                        icon: Icons.wifi_rounded,
                        title: 'About & WiFi hotspots',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const AboutPage()),
                        ),
                      ),
                      _MenuRow(
                        icon: Icons.info_outline_rounded,
                        title: 'App version',
                        trailingText: appVersion.isEmpty ? '—' : appVersion,
                      ),
                    ]),
                    const SizedBox(height: AppSpacing.xl),
                    _Group(children: [
                      _MenuRow(
                        icon: Icons.logout_rounded,
                        title: 'Log out',
                        danger: true,
                        onTap: _confirmLogout,
                      ),
                    ]),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(left: AppSpacing.xs, bottom: AppSpacing.sm),
        child: Text(text.toUpperCase(),
            style: GoogleFonts.poppins(
                color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.1)),
      );

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl - 4),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.amber,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.4), width: 3),
                ),
                child: Text(_initials,
                    style: GoogleFonts.poppins(color: AppColors.deep, fontSize: 22, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    InkWell(
                      onTap: _copyMemberCode,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(memberCode.isEmpty ? 'No member code' : memberCode,
                              style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 13)),
                          if (memberCode.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.copy_rounded, size: 14, color: AppColors.textSecondary),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              children: [
                const Icon(Icons.stars_rounded, color: AppColors.amber, size: 28),
                const SizedBox(width: AppSpacing.md),
                Text('Available points',
                    style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 13)),
                const Spacer(),
                Text(PointsCard.format(totalPoints),
                    style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final List<Widget> children;
  const _Group({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md + 4),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 56, color: AppColors.outline),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  const _InfoRow({required this.icon, required this.title, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
      child: Row(
        children: [
          Icon(icon, color: AppColors.amberSoft, size: 22),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 12)),
                Text(value.isEmpty ? 'Not set' : value,
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      color: value.isEmpty ? AppColors.textMuted : AppColors.textPrimary,
                    )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailingText;
  final bool danger;
  final VoidCallback? onTap;
  const _MenuRow({required this.icon, required this.title, this.trailingText, this.danger = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.loss : AppColors.textPrimary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md + 2),
        child: Row(
          children: [
            Icon(icon, color: danger ? AppColors.loss : AppColors.amberSoft, size: 22),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Text(title,
                  style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w500, color: color)),
            ),
            if (trailingText != null)
              Text(trailingText!, style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 13))
            else if (onTap != null && !danger)
              const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorBanner({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.loss.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.loss.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: AppColors.loss),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text("Couldn't refresh your profile.",
                style: GoogleFonts.poppins(fontSize: 13)),
          ),
          TextButton(
            onPressed: onRetry,
            child: Text('Retry', style: GoogleFonts.poppins(color: AppColors.amber, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
