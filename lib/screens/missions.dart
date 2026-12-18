import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../data.dart';
import '../theme.dart';
import 'profile.dart';

class MisiScreen extends StatefulWidget {
  const MisiScreen({super.key});

  @override
  State<MisiScreen> createState() => _MisiScreenState();
}

class _MisiScreenState extends State<MisiScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  int _levelFor(int xp) => levelFor(xp);

  int _floorFor(int level) => levelFloor(level);

  int _nextFor(int level) => levelNext(level);

  String _levelName(int level) => levelName(level);

  Future<void> _claim(String key, int xp, String title) async {
    try {
      await Db.claimMission(key, xp);
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🎉', style: TextStyle(fontSize: 50)),
                const SizedBox(height: 10),
                const Text(
                  'Hadiah Diklaim!',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                ),
                const SizedBox(height: 6),
                Text(
                  'Selamat! Kamu mendapatkan +$xp XP dari misi:\n"$title"',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Mantap! 🚀'),
                ),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) toast(context, 'Gagal mengklaim reward: $e');
    }
  }

  void _showDailyTip(String key, int xp) {
    final tips = [
      'Aturan 50/30/20: Alokasikan 50% untuk kebutuhan kuliah/kos, 30% untuk jajan/keinginan, dan 20% langsung ditabung atau investasi.',
      'Hindari belanja saat lapar atau sedih! Kebanyakan pembelian khilaf terjadi saat kondisi emosional sedang tidak stabil.',
      'Catat uang sekecil apa pun: Pengeluaran parkir Rp 2.000 dan jajan cilok Rp 5.000 bisa jadi ratusan ribu kalau dikumpulkan sebulan!',
      'Membawa botol minum sendiri ke kampus bisa menghemat Rp 5.000 - Rp 15.000 per hari, atau sampai Rp 300.000 sebulan.',
      'Trik 24 Jam: Saat ingin membeli barang non-pokok, tunggu 24 jam. Sering kali keinginan membelinya langsung hilang.',
    ];
    final tip = tips[DateTime.now().day % tips.length];

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Text('💡 ', style: TextStyle(fontSize: 22)),
            Text(
              'Fin-Tip Hari Ini',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
          ],
        ),
        content: Text(
          tip,
          style: const TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _claim(key, xp, 'Tips Finansial Hari Ini');
            },
            child: Text('Paham & Klaim +$xp XP'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Misi & Gamifikasi'),
      bottom: TabBar(
        controller: _tabCtrl,
        indicatorColor: kBlue,
        labelColor: kBlue,
        unselectedLabelColor: Colors.grey,
        tabs: const [
          Tab(icon: Icon(Icons.wb_sunny_outlined, size: 20), text: 'Harian'),
          Tab(
            icon: Icon(Icons.date_range_outlined, size: 20),
            text: 'Tantangan',
          ),
          Tab(
            icon: Icon(Icons.military_tech_outlined, size: 20),
            text: 'Lencana',
          ),
        ],
      ),
    ),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: Db.me.snapshots(),
      builder: (context, userSnap) {
        final profile = userSnap.data?.data() ?? <String, dynamic>{};
        final bonusXp = ((profile['bonusXp'] as num?)?.toInt() ?? 0);
        final claimedMissions =
            ((profile['claimedMissions'] as List?) ?? const [])
                .map((e) => e.toString())
                .toSet();
        final activeReward = (profile['paytrackActiveReward'] as num?)?.toInt();
        final rawName = (profile['name'] ?? '') as String;
        final fullName = rawName.isNotEmpty
            ? rawName
            : (Db.user.displayName ?? 'Pengguna');

        return withTx((txs) {
          final streak = getStreakInfo(txs);
          final totalXp = (txs.length * 5) + bonusXp;
          final level = _levelFor(totalXp);
          final floor = _floorFor(level);
          final next = _nextFor(level);
          final progress = level >= 5
              ? 1.0
              : ((totalXp - floor) / (next - floor)).clamp(0.0, 1.0).toDouble();

          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          final todayKey = '${today.year}_${today.month}_${today.day}';
          final weekNumber =
              ((now.difference(DateTime(now.year, 1, 1)).inDays) / 7).ceil();
          final weekKey = '${now.year}_W$weekNumber';

          // Filter transaksi
          final todayTxs = txs
              .where(
                (x) =>
                    x.date.year == today.year &&
                    x.date.month == today.month &&
                    x.date.day == today.day,
              )
              .toList();
          final last7Txs = txs
              .where(
                (x) =>
                    today
                            .difference(
                              DateTime(x.date.year, x.date.month, x.date.day),
                            )
                            .inDays >=
                        0 &&
                    today
                            .difference(
                              DateTime(x.date.year, x.date.month, x.date.day),
                            )
                            .inDays <
                        7,
              )
              .toList();

          // Definisi Misi Harian
          final dailyMissions = [
            _MissionItem(
              id: 'daily_tx_$todayKey',
              title: 'Catat Transaksi Hari Ini',
              desc: 'Simpan minimal 1 pengeluaran atau pemasukan hari ini.',
              xp: 25,
              icon: Icons.edit_note,
              color: kBlue,
              isDone: streak.hasLoggedToday,
              isClaimed: claimedMissions.contains('daily_tx_$todayKey'),
            ),
            _MissionItem(
              id: 'daily_mood_$todayKey',
              title: 'Ekspresikan Perasaan Belanja',
              desc:
                  'Catat transaksi hari ini dengan memilih Mood (Khilaf/Butuh/Santai).',
              xp: 20,
              icon: Icons.sentiment_satisfied_alt,
              color: const Color(0xFF8B5CF6),
              isDone: todayTxs.any((x) => x.mood != null),
              isClaimed: claimedMissions.contains('daily_mood_$todayKey'),
            ),
            _MissionItem(
              id: 'daily_tip_$todayKey',
              title: 'Fin-Tip Edukasi Hari Ini',
              desc: 'Baca 1 tips keuangan singkat khusus mahasiswa.',
              xp: 15,
              icon: Icons.lightbulb_outline,
              color: const Color(0xFFF59E0B),
              isDone: claimedMissions.contains('daily_tip_$todayKey'),
              isClaimed: claimedMissions.contains('daily_tip_$todayKey'),
              customAction: () => _showDailyTip('daily_tip_$todayKey', 15),
            ),
          ];

          // Definisi Tantangan Mingguan
          final weeklyChallenges = [
            _MissionItem(
              id: 'weekly_streak3_$weekKey',
              title: 'Nyalakan Api Streak 3 Hari',
              desc: 'Catat transaksi 3 hari berturut-turut tanpa jeda.',
              xp: 60,
              icon: Icons.local_fire_department,
              color: const Color(0xFFEF4444),
              isDone: streak.count >= 3,
              isClaimed: claimedMissions.contains('weekly_streak3_$weekKey'),
            ),
            _MissionItem(
              id: 'weekly_tx5_$weekKey',
              title: 'Review Rajin (5 Transaksi)',
              desc:
                  'Simpan minimal 5 catatan transaksi dalam 7 hari terakhir (${last7Txs.length}/5).',
              xp: 50,
              icon: Icons.view_timeline_outlined,
              color: const Color(0xFF10B981),
              isDone: last7Txs.length >= 5,
              isClaimed: claimedMissions.contains('weekly_tx5_$weekKey'),
            ),
            _MissionItem(
              id: 'weekly_food_track_$weekKey',
              title: 'Pantau Jajan Kuliner',
              desc:
                  'Catat pengeluaran kategori Makanan minggu ini agar tidak boncos.',
              xp: 40,
              icon: Icons.restaurant,
              color: const Color(0xFFF97316),
              isDone: last7Txs.any((x) => !x.isIn && x.cat == 'Makanan'),
              isClaimed: claimedMissions.contains('weekly_food_track_$weekKey'),
            ),
          ];

          // Definisi Lencana Pencapaian
          final badges = [
            _BadgeItem(
              id: 'badge_first_step',
              title: 'Langkah Pertama',
              desc: 'Mencatat transaksi pertama kali di PayTrack.',
              icon: Icons.rocket_launch,
              color: const Color(0xFF3B82F6),
              xp: 30,
              unlocked: txs.isNotEmpty,
              claimed: claimedMissions.contains('badge_first_step'),
            ),
            _BadgeItem(
              id: 'badge_streak_3',
              title: 'Penjaga Api 🔥',
              desc: 'Mencapai rekor streak 3 hari berturut-turut.',
              icon: Icons.local_fire_department,
              color: const Color(0xFFEF4444),
              xp: 50,
              unlocked: streak.count >= 3,
              claimed: claimedMissions.contains('badge_streak_3'),
            ),
            _BadgeItem(
              id: 'badge_streak_7',
              title: 'Master Konsistensi ⚡',
              desc: 'Mencapai rekor streak 7 hari berturut-turut.',
              icon: Icons.bolt,
              color: const Color(0xFFF59E0B),
              xp: 120,
              unlocked: streak.count >= 7,
              claimed: claimedMissions.contains('badge_streak_7'),
            ),
            _BadgeItem(
              id: 'badge_food_guard',
              title: 'Anak Kos Mandiri 🍜',
              desc: 'Mencatat minimal 5 transaksi kategori Makanan.',
              icon: Icons.ramen_dining,
              color: const Color(0xFF10B981),
              xp: 40,
              unlocked:
                  txs.where((x) => !x.isIn && x.cat == 'Makanan').length >= 5,
              claimed: claimedMissions.contains('badge_food_guard'),
            ),
            _BadgeItem(
              id: 'badge_coffee_lover',
              title: 'Anak Senja / Kopi ☕',
              desc: 'Mencatat transaksi dengan mood Nongkrong atau Kopi.',
              icon: Icons.coffee,
              color: const Color(0xFFB45309),
              xp: 35,
              unlocked: txs.any((x) => x.mood == 'santai'),
              claimed: claimedMissions.contains('badge_coffee_lover'),
            ),
            _BadgeItem(
              id: 'badge_khilaf_survivor',
              title: 'Survivor Khilaf 🛡️',
              desc: 'Jujur mengakui transaksi ber-mood Khilaf di catatanmu.',
              icon: Icons.shield,
              color: const Color(0xFF8B5CF6),
              xp: 45,
              unlocked: txs.any((x) => x.mood == 'khilaf'),
              claimed: claimedMissions.contains('badge_khilaf_survivor'),
            ),
            _BadgeItem(
              id: 'badge_level_3',
              title: 'Sultan Bijak 👑',
              desc: 'Mencapai Level 3: Ahli Anggaran.',
              icon: Icons.workspace_premium,
              color: const Color(0xFFEC4899),
              xp: 100,
              unlocked: level >= 3,
              claimed: claimedMissions.contains('badge_level_3'),
            ),
            _BadgeItem(
              id: 'badge_legend',
              title: 'Legenda PayTrack 🌟',
              desc: 'Mencapai Level 5: Legenda Finansial Tertinggi.',
              icon: Icons.military_tech,
              color: const Color(0xFFFFB703),
              xp: 250,
              unlocked: level >= 5,
              claimed: claimedMissions.contains('badge_legend'),
            ),
          ];

          return Column(
            children: [
              // Header Hero Banner
              Container(
                margin: const EdgeInsets.all(16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1D4ED8), Color(0xFF0F172A)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: kBlue.withAlpha(50),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        RewardedAvatar(
                          photo: profile['photo'] as String?,
                          name: fullName,
                          activeReward: activeReward,
                          radius: 24,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    'Level $level',
                                    style: const TextStyle(
                                      color: Color(0xFFFFD166),
                                      fontWeight: FontWeight.w900,
                                      fontSize: 16,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white12,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      _levelName(level),
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$totalXp XP Terkumpul',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Streak Flame Badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: streak.count > 0
                                ? const Color(0xFFEF4444).withAlpha(50)
                                : Colors.white10,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: streak.count > 0
                                  ? const Color(0xFFEF4444)
                                  : Colors.white24,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                streak.count > 0 ? '🔥' : '❄️',
                                style: const TextStyle(fontSize: 15),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${streak.count} Hari',
                                style: TextStyle(
                                  color: streak.count > 0
                                      ? const Color(0xFFFF8B7D)
                                      : Colors.white60,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 7,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          Color(0xFFFFD166),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      level >= 5
                          ? 'Level Maksimal! Kamu adalah Legenda PayTrack.'
                          : '${next - totalXp} XP lagi untuk naik ke Level ${level + 1}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),

              // Tab Views
              Expanded(
                child: TabBarView(
                  controller: _tabCtrl,
                  children: [
                    // Tab 1: Misi Harian
                    ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      children: [
                        for (final m in dailyMissions) _buildMissionCard(m),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.blue.withAlpha(20),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.info_outline, size: 18, color: kBlue),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Misi harian diperbarui setiap hari pada pukul 00:00.',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    // Tab 2: Tantangan Mingguan
                    ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      children: [
                        for (final m in weeklyChallenges) _buildMissionCard(m),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.purple.withAlpha(20),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.military_tech_outlined,
                                size: 18,
                                color: Colors.purple,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Tantangan mingguan memberi XP lebih besar untuk mempercepat kenaikan levelmu!',
                                  style: TextStyle(fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    // Tab 3: Lencana (Badges)
                    ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      children: [for (final b in badges) _buildBadgeCard(b)],
                    ),
                  ],
                ),
              ),
            ],
          );
        });
      },
    ),
  );

  Widget _buildMissionCard(_MissionItem m) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: m.isClaimed
              ? Colors.grey.withAlpha(40)
              : (m.isDone ? kGreen.withAlpha(80) : Colors.grey.withAlpha(60)),
        ),
      ),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: m.isClaimed
                  ? Colors.grey.withAlpha(30)
                  : (m.isDone ? kGreen.withAlpha(30) : m.color.withAlpha(25)),
              child: Icon(
                m.isClaimed ? Icons.check_circle : m.icon,
                color: m.isClaimed
                    ? Colors.grey
                    : (m.isDone ? kGreen : m.color),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: m.isClaimed ? Colors.grey : null,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    m.desc,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: m.isClaimed
                          ? Colors.grey
                          : Theme.of(
                              context,
                            ).colorScheme.onSurface.withAlpha(200),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: m.isClaimed
                          ? Colors.grey.withAlpha(20)
                          : kBlue.withAlpha(20),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '+${m.xp} XP',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: m.isClaimed ? Colors.grey : kBlue,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (m.isClaimed)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.grey.withAlpha(25),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Diklaim ✓',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey,
                  ),
                ),
              )
            else if (m.isDone)
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: kGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: () => _claim(m.id, m.xp, m.title),
                child: const Text('Klaim', style: TextStyle(fontSize: 12)),
              )
            else if (m.customAction != null)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: m.color,
                  side: BorderSide(color: m.color),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                onPressed: m.customAction,
                child: const Text('Buka', style: TextStyle(fontSize: 11.5)),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.grey.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Sedang Berjalan',
                  style: TextStyle(fontSize: 10.5, color: Colors.grey),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadgeCard(_BadgeItem b) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: b.unlocked ? b.color.withAlpha(80) : Colors.grey.withAlpha(50),
        ),
      ),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: b.unlocked
                    ? LinearGradient(
                        colors: [b.color, b.color.withAlpha(160)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: b.unlocked ? null : Colors.grey.withAlpha(40),
                boxShadow: b.unlocked
                    ? [
                        BoxShadow(
                          color: b.color.withAlpha(70),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                b.icon,
                color: b.unlocked ? Colors.white : Colors.grey,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        b.title,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: b.unlocked ? null : Colors.grey,
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (b.unlocked)
                        const Icon(Icons.verified, size: 15, color: kGreen)
                      else
                        const Icon(
                          Icons.lock_outline,
                          size: 14,
                          color: Colors.grey,
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    b.desc,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: b.unlocked
                          ? Theme.of(
                              context,
                            ).colorScheme.onSurface.withAlpha(200)
                          : Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (b.claimed)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: kGreen.withAlpha(20),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  'Terbuka ✨',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: kGreen,
                  ),
                ),
              )
            else if (b.unlocked)
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF59E0B),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  minimumSize: Size.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                onPressed: () => _claim(b.id, b.xp, b.title),
                child: Text(
                  'Klaim +${b.xp}',
                  style: const TextStyle(fontSize: 11),
                ),
              )
            else
              Text(
                '+${b.xp} XP',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MissionItem {
  final String id, title, desc;
  final int xp;
  final IconData icon;
  final Color color;
  final bool isDone, isClaimed;
  final VoidCallback? customAction;

  const _MissionItem({
    required this.id,
    required this.title,
    required this.desc,
    required this.xp,
    required this.icon,
    required this.color,
    required this.isDone,
    required this.isClaimed,
    this.customAction,
  });
}

class _BadgeItem {
  final String id, title, desc;
  final IconData icon;
  final Color color;
  final int xp;
  final bool unlocked, claimed;

  const _BadgeItem({
    required this.id,
    required this.title,
    required this.desc,
    required this.icon,
    required this.color,
    required this.xp,
    required this.unlocked,
    required this.claimed,
  });
}
