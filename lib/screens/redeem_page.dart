import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme.dart';
import '../services/app_config_service.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class RedeemPage extends StatefulWidget {
  final String memberCode;

  const RedeemPage({
    super.key,
    required this.memberCode,
  });

  @override
  State<RedeemPage> createState() => _RedeemPageState();
}

class _RedeemPageState extends State<RedeemPage> {
  static const String baseUrl = 'https://54.255.150.15/mobile-api';

  final TextEditingController searchController = TextEditingController();

  String selectedCategory = 'All';
  String searchText = '';

  late Future<RewardResponse> rewardsFuture;

  List<Reward> allRewards = [];
  List<Reward> filteredRewards = [];
  List<String> categories = const ['All'];

  double remainingPoints = 0.0;
  bool isRedeeming = false;

  @override
  void initState() {
    super.initState();

    rewardsFuture = fetchRewards();

    searchController.addListener(() {
      searchText = searchController.text;
      filterRewards();
    });

    fetchProfilePoints();
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  double _parsePoints(dynamic value) {
    if (value is num) return value.toDouble();

    if (value is String) {
      return double.tryParse(value) ?? 0.0;
    }

    return 0.0;
  }

  Future<void> fetchProfilePoints() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');

      if (token == null || token.isEmpty) {
        debugPrint('No token found');
        return;
      }

      final response = await http.post(
        Uri.parse('$baseUrl/profile'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      debugPrint('Profile Status: ${response.statusCode}');
      debugPrint('Profile Response: ${response.body}');

      if (response.statusCode != 200) {
        debugPrint('Profile request failed');
        return;
      }

      final Map<String, dynamic> data = jsonDecode(response.body);

      if (data['success'] == true && data['user'] != null) {
        final user = data['user'];

        final points = _parsePoints(
          user['total_points'] ??
              user['points'] ??
              user['remaining_points'] ??
              0,
        );

        if (mounted) {
          setState(() {
            remainingPoints = points;
          });
        }

        debugPrint('POINTS LOADED: $points');
      } else {
        debugPrint('Invalid profile response: $data');
      }
    } catch (e, stackTrace) {
      debugPrint('Profile Points Error: $e');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<RewardResponse> fetchRewards() async {
    final response = await http.get(
      Uri.parse(
        '$baseUrl/rewards?member_code=${Uri.encodeComponent(widget.memberCode)}',
      ),
      headers: {'Content-Type': 'application/json'},
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to load rewards');
    }

    final Map<String, dynamic> data = jsonDecode(response.body);

    if (data['success'] != true) {
      throw Exception(data['message'] ?? 'API returned failure');
    }

    final rewardsJson = data['rewards'] as List? ?? [];

    final rewards = rewardsJson
        .map((item) => Reward.fromJson(item as Map<String, dynamic>))
        .toList();

    final apiCategories =
        (data['categories'] as List?)?.map((e) => e.toString()).toList() ??
            const ['All'];

    allRewards = rewards;
    categories = apiCategories.isEmpty ? const ['All'] : apiCategories;

    if (!categories.contains(selectedCategory)) {
      selectedCategory = 'All';
    }

    filteredRewards = List.from(allRewards);

    return RewardResponse(
      rewards: rewards,
      categories: categories,
    );
  }

  void filterRewards() {
    final query = searchText.toLowerCase().trim();

    setState(() {
      filteredRewards = allRewards.where((reward) {
        final matchesSearch =
            reward.title.toLowerCase().contains(query) ||
                reward.description.toLowerCase().contains(query);

        final matchesCategory =
            selectedCategory == 'All' || reward.category == selectedCategory;

        return matchesSearch && matchesCategory;
      }).toList();
    });
  }

  Future<void> redeemReward(Reward reward) async {
    if (isRedeeming) return;

    setState(() => isRedeeming = true);

    try {
      final token = await _getToken();

      if (token == null || token.isEmpty) {
        throw Exception('No authentication token found');
      }

      final response = await http.post(
        Uri.parse('$baseUrl/redeem'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({
          'member_code': widget.memberCode,
          'reward_id': reward.id,
        }),
      );

      final Map<String, dynamic> data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        final updatedPoints = _parsePoints(
          data['total_points'] ??
              data['remaining_points'] ??
              data['points'] ??
              remainingPoints,
        );

        if (mounted) {
          setState(() {
            remainingPoints = updatedPoints;
            rewardsFuture = fetchRewards();
          });
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                data['message'] ?? 'Reward redeemed successfully',
              ),
              backgroundColor: AppColors.gain,
            ),
          );
        }

        await fetchProfilePoints();
        await rewardsFuture;

        if (mounted) {
          filterRewards();
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                data['message'] ?? 'Failed to redeem reward',
              ),
              backgroundColor: AppColors.loss,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Redeem failed. Please check your connection and try again.'),
            backgroundColor: AppColors.loss,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => isRedeeming = false);
      }
    }
  }

  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token');
  }


  static String _fmt(double v) => v.toStringAsFixed(v % 1 == 0 ? 0 : 2);

  Future<void> _confirmRedeem(Reward reward) async {
    final remaining = remainingPoints - reward.pointsRequired;
    final ok = await showModalBottomSheet<bool>(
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: AppColors.outline, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: SizedBox(width: 64, height: 64, child: _RewardImage(url: reward.imageUrl)),
                  ),
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Redeem this reward?',
                            style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 12)),
                        Text(reward.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              _SummaryRow('Your balance', '${_fmt(remainingPoints)} pts'),
              _SummaryRow('Cost', '−${_fmt(reward.pointsRequired)} pts', color: AppColors.loss),
              const Divider(color: AppColors.outline, height: AppSpacing.xl),
              _SummaryRow('After redeem', '${_fmt(remaining)} pts', bold: true),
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
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
                      ),
                      child: const Text('Confirm'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) await redeemReward(reward);
  }

  Future<void> _refresh() async {
    await fetchProfilePoints();
    setState(() => rewardsFuture = fetchRewards());
    await rewardsFuture;
    filterRewards();
  }

  @override
  Widget build(BuildContext context) {
    // Dashboard switch (App Settings): rewards list -> "Coming soon"
    return ValueListenableBuilder<AppConfig>(
      valueListenable: AppConfigService.instance.config,
      builder: (context, config, _) => config.rewardsStoreComingSoon ? _comingSoon() : _rewards(context),
    );
  }

  Widget _comingSoon() {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Rewards', style: GoogleFonts.poppins(fontSize: 24, fontWeight: FontWeight.w700)),
              const Expanded(
                child: Center(
                  child: _EmptyState(
                    icon: Icons.rocket_launch_rounded,
                    title: 'Coming soon',
                    message: 'The rewards store is getting ready. Keep earning points and check back soon.',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rewards(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: FutureBuilder<RewardResponse>(
          future: rewardsFuture,
          builder: (context, snapshot) {
            final loading = snapshot.connectionState == ConnectionState.waiting;

            return RefreshIndicator(
              color: AppColors.amber,
              onRefresh: _refresh,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // Title + balance
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Rewards', style: GoogleFonts.poppins(fontSize: 24, fontWeight: FontWeight.w700)),
                          const SizedBox(height: AppSpacing.lg),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md + 2),
                            decoration: BoxDecoration(
                              gradient: AppColors.heroGradient,
                              borderRadius: BorderRadius.circular(AppRadius.md + 4),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.stars_rounded, color: AppColors.amber, size: 30),
                                const SizedBox(width: AppSpacing.md),
                                Text('Your balance',
                                    style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 13)),
                                const Spacer(),
                                Text('${_fmt(remainingPoints)} pts',
                                    style: GoogleFonts.poppins(fontSize: 22, fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          TextField(
                            controller: searchController,
                            style: GoogleFonts.poppins(color: Colors.white),
                            cursorColor: AppColors.amber,
                            decoration: InputDecoration(
                              hintText: 'Search rewards',
                              hintStyle: GoogleFonts.poppins(color: AppColors.textMuted),
                              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMuted),
                              suffixIcon: searchText.isEmpty
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                                      onPressed: searchController.clear,
                                    ),
                              filled: true,
                              fillColor: AppColors.surface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(AppRadius.pill),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Categories
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 56,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 0),
                        scrollDirection: Axis.horizontal,
                        itemCount: categories.length,
                        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
                        itemBuilder: (_, index) {
                          final category = categories[index];
                          final selected = selectedCategory == category;
                          return ChoiceChip(
                            label: Text(category),
                            selected: selected,
                            showCheckmark: false,
                            labelStyle: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                              color: selected ? Colors.black : AppColors.textSecondary,
                            ),
                            selectedColor: AppColors.amber,
                            backgroundColor: AppColors.surface,
                            side: BorderSide.none,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
                            onSelected: (_) {
                              setState(() => selectedCategory = category);
                              filterRewards();
                            },
                          );
                        },
                      ),
                    ),
                  ),

                  const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),

                  if (loading)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                      sliver: SliverGrid(
                        gridDelegate: _gridDelegate,
                        delegate: SliverChildBuilderDelegate(
                          (_, __) => Container(
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(AppRadius.md + 2),
                            ),
                          ),
                          childCount: 4,
                        ),
                      ),
                    )
                  else if (snapshot.hasError)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _EmptyState(
                        icon: Icons.wifi_off_rounded,
                        title: "Couldn't load rewards",
                        message: 'Check your connection and try again.',
                        actionLabel: 'Retry',
                        onAction: _refresh,
                      ),
                    )
                  else if (filteredRewards.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _EmptyState(
                        icon: Icons.card_giftcard_rounded,
                        title: searchText.isEmpty ? 'No rewards yet' : 'No matches',
                        message: searchText.isEmpty
                            ? 'New rewards are added often. Check back soon.'
                            : 'Try a different search or category.',
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                      sliver: SliverGrid(
                        gridDelegate: _gridDelegate,
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final reward = filteredRewards[index];
                            return RewardCard(
                              reward: reward,
                              currentPoints: remainingPoints,
                              busy: isRedeeming,
                              onRedeem: () => _confirmRedeem(reward),
                            );
                          },
                          childCount: filteredRewards.length,
                        ),
                      ),
                    ),

                  const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xl)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  static const _gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 2,
    childAspectRatio: 0.68,
    crossAxisSpacing: AppSpacing.md,
    mainAxisSpacing: AppSpacing.md,
  );
}

class RewardResponse {
  final List<Reward> rewards;
  final List<String> categories;

  RewardResponse({
    required this.rewards,
    required this.categories,
  });
}

class Reward {
  final int id;
  final String title;
  final String category;
  final String description;
  final String imageUrl;
  final double pointsRequired;
  final int stock;

  Reward({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.imageUrl,
    required this.pointsRequired,
    required this.stock,
  });

  factory Reward.fromJson(Map<String, dynamic> json) {
    return Reward(
      id: json['id'] is num
          ? (json['id'] as num).toInt()
          : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      title: json['title']?.toString() ?? '',
      category: json['category']?.toString() ?? 'All',
      description: json['description']?.toString() ?? '',
      imageUrl: json['image_url']?.toString() ?? '',
      pointsRequired: json['points_required'] is num
          ? (json['points_required'] as num).toDouble()
          : double.tryParse(
                  json['points_required']?.toString() ?? '0',
                ) ??
              0.0,
      stock: json['stock'] is num
          ? (json['stock'] as num).toInt()
          : int.tryParse(json['stock']?.toString() ?? '0') ?? 0,
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final bool bold;
  const _SummaryRow(this.label, this.value, {this.color, this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label, style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 14)),
          const Spacer(),
          Text(value,
              style: GoogleFonts.poppins(
                fontSize: bold ? 16 : 14,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: color ?? AppColors.textPrimary,
              )),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  const _EmptyState({required this.icon, required this.title, required this.message, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 48, color: AppColors.textMuted),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: AppSpacing.xs),
          Text(message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 13)),
          if (actionLabel != null) ...[
            const SizedBox(height: AppSpacing.lg),
            ElevatedButton(
              onPressed: onAction,
              style: ElevatedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

class _RewardImage extends StatelessWidget {
  final String url;
  const _RewardImage({required this.url});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: AppColors.surfaceHigh,
      child: const Center(child: Icon(Icons.card_giftcard_rounded, size: 36, color: AppColors.textMuted)),
    );
    if (url.isEmpty) return placeholder;
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => placeholder,
      loadingBuilder: (_, child, progress) => progress == null ? child : placeholder,
    );
  }
}

class RewardCard extends StatelessWidget {
  final Reward reward;
  final double currentPoints;
  final VoidCallback onRedeem;
  final bool busy;

  const RewardCard({
    super.key,
    required this.reward,
    required this.currentPoints,
    required this.onRedeem,
    this.busy = false,
  });

  bool get isComingSoon => reward.stock <= 0 || reward.stock == 9999;

  @override
  Widget build(BuildContext context) {
    final affordable = currentPoints >= reward.pointsRequired;
    final canRedeem = affordable && !isComingSoon && !busy;
    final cost = reward.pointsRequired.toStringAsFixed(reward.pointsRequired % 1 == 0 ? 0 : 2);
    final lowStock = !isComingSoon && reward.stock <= 5;

    String buttonLabel;
    if (isComingSoon) {
      buttonLabel = 'Coming soon';
    } else if (!affordable) {
      final need = reward.pointsRequired - currentPoints;
      buttonLabel = 'Need ${need.toStringAsFixed(need % 1 == 0 ? 0 : 2)} more';
    } else {
      buttonLabel = 'Redeem';
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md + 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _RewardImage(url: reward.imageUrl),
                if (lowStock || isComingSoon)
                  Positioned(
                    top: AppSpacing.sm,
                    left: AppSpacing.sm,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 3),
                      decoration: BoxDecoration(
                        color: isComingSoon ? Colors.black54 : AppColors.loss,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        isComingSoon ? 'Soon' : 'Only ${reward.stock} left',
                        style: GoogleFonts.poppins(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.white),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md - 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reward.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13, height: 1.3),
                ),
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    const Icon(Icons.stars_rounded, color: AppColors.amber, size: 16),
                    const SizedBox(width: 4),
                    Text('$cost pts',
                        style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.amberSoft)),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  height: 36,
                  child: ElevatedButton(
                    onPressed: canRedeem ? onRedeem : null,
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      disabledBackgroundColor: AppColors.surfaceHigh,
                      disabledForegroundColor: AppColors.textMuted,
                      textStyle: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
                    ),
                    child: busy && affordable && !isComingSoon
                        ? const SizedBox(
                            width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                        : Text(buttonLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
