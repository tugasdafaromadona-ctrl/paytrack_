import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme.dart';
import '../data.dart';
import '../l10n.dart';
import '../notif.dart';
import 'chart.dart';
import 'target.dart';
import 'reminder.dart';
import 'profile.dart';
import 'missions.dart';

// Daftar mood (label, emoji, warna). Key harus sama dengan yang dipakai moodOf().
// Jika sudah ada kMoods di data.dart, hapus deklarasi ini.
const Map<String, (String, String, Color)> kMoods = {
  'khilaf': ('Khilaf', '😭', Color(0xFFEF4444)),
  'butuh': ('Butuh', '🙏', Color(0xFF16A34A)),
  'senang': ('Senang', '😊', Color(0xFFF59E0B)),
  'stres': ('Stres', '😫', Color(0xFF8B5CF6)),
  'terencana': ('Terencana', '🎯', Color(0xFF0B63F6)),
  'santai': ('Nongkrong', '☕', Color(0xFFF59E0B)),
};

/// Dialog pemberitahuan saat saldo tidak cukup / habis.
/// [balance] = saldo saat ini, [needed] = besar saldo yang akan berkurang.
Future<void> showInsufficientBalance(
  BuildContext context,
  num balance,
  num needed,
) {
  final empty = balance <= 0;
  final shortage = needed - balance;
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      icon: const Icon(
        Icons.account_balance_wallet_outlined,
        color: kRed,
        size: 40,
      ),
      title: Text(empty ? 'Saldo Habis' : 'Saldo Tidak Cukup'),
      content: Text(
        empty
            ? 'Saldo kamu saat ini ${rp(balance)}, jadi pengeluaran/pengurangan sebesar ${rp(needed)} tidak dapat dicatat.\n\n'
                  'Tambah pemasukan terlebih dahulu.'
            : 'Saldo kamu saat ini ${rp(balance)}, sedangkan transaksi ini mengurangi saldo sebesar ${rp(needed)} (kurang ${rp(shortage)}).\n\n'
                  'Transaksi tidak dapat disimpan. Kecilkan nominal atau tambah pemasukan terlebih dahulu.',
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Mengerti'),
        ),
      ],
    ),
  );
}

// Shell + bottom nav
class MainShell extends StatelessWidget {
  const MainShell({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: tabNotifier,
    builder: (c, i, _) => Scaffold(
      body: IndexedStack(
        index: i,
        children: const [
          DashboardScreen(),
          RiwayatScreen(),
          GrafikScreen(),
          TargetScreen(),
          ProfilScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (v) => tabNotifier.value = v,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: t('Beranda'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long),
            label: t('Transaksi'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.bar_chart_outlined),
            selectedIcon: const Icon(Icons.bar_chart),
            label: t('Grafik'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.flag_outlined),
            selectedIcon: const Icon(Icons.flag),
            label: t('Target'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: t('Profil'),
          ),
        ],
      ),
    ),
  );
}

// ---------- Kartu Kalkulator Pengeluaran Santai (Seblak / Kopi) ----------
class FunExpenseCard extends StatefulWidget {
  final num monthExpense;
  final int khilafCount;
  const FunExpenseCard({
    super.key,
    required this.monthExpense,
    required this.khilafCount,
  });

  @override
  State<FunExpenseCard> createState() => _FunExpenseCardState();
}

class _FunExpenseCardState extends State<FunExpenseCard> {
  int _itemIndex = 0;

  @override
  Widget build(BuildContext context) {
    final item = kFunItems[_itemIndex % kFunItems.length];
    final (count, _) = funEquiv(widget.monthExpense, item);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFF7ED), Color(0xFFFFFBEB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF97316).withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF97316).withAlpha(30),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(item.emoji, style: const TextStyle(fontSize: 20)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kalkulator Pengeluaran Santai',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: Color(0xFF9A3412),
                      ),
                    ),
                    Text(
                      'Setara dengan $count ${item.unit} ${item.name}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFFC2410C),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => setState(
                  () => _itemIndex = (_itemIndex + 1) % kFunItems.length,
                ),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEA580C).withAlpha(20),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.swap_horiz,
                        size: 14,
                        color: Color(0xFFC2410C),
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Ganti',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFC2410C),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            widget.monthExpense > 0
                ? 'Total pengeluaranmu bulan ini (${rp(widget.monthExpense)}) setara dengan membeli $count ${item.unit} ${item.name}!'
                : 'Belum ada pengeluaran bulan ini. Dompetmu masih aman!',
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF7C2D12),
              height: 1.35,
            ),
          ),
          if (widget.khilafCount > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withAlpha(20),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('😭', style: TextStyle(fontSize: 12)),
                  const SizedBox(width: 6),
                  Text(
                    '${widget.khilafCount} transaksi berlabel Khilaf bulan ini',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB91C1C),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------- Kartu Skor Kesehatan Finansial ----------
class HealthScoreCard extends StatelessWidget {
  final FinancialHealth health;
  const HealthScoreCard({super.key, required this.health});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: health.color.withAlpha(20),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: health.color.withAlpha(60)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: health.color.withAlpha(35),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text(health.emoji, style: const TextStyle(fontSize: 22)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Skor Keuangan: ${health.score}/100',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: health.color,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: health.color.withAlpha(30),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        health.status,
                        style: TextStyle(
                          color: health.color,
                          fontWeight: FontWeight.w800,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  health.tip,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF334155),
                    height: 1.3,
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

// Beranda
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashState();
}

class _DashState extends State<DashboardScreen> {
  bool hide = false;

  @override
  void initState() {
    super.initState();
    Db.ensureProfile();
    Notif.requestPermission().then((_) => Notif.syncAll());
  }

  Widget mini(Color c, IconData i, String l, num v) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: c.withAlpha(25),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(i, size: 16, color: c),
            const SizedBox(width: 4),
            Text(l, style: TextStyle(fontSize: 11, color: c)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          hide ? 'Rp ••••' : rp(v),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 13,
            color: kDark,
          ),
        ),
      ],
    ),
  );

  Widget _banner(
    IconData icon,
    Color color,
    String title,
    String sub,
    VoidCallback onTap,
  ) => Box(
    onTap: onTap,
    child: Row(
      children: [
        CircleAvatar(
          backgroundColor: color.withAlpha(30),
          child: Icon(icon, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(sub, style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
        const Icon(Icons.chevron_right),
      ],
    ),
  );

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: Db.me.snapshots(),
    builder: (context, us) {
      final m = us.data?.data() ?? <String, dynamic>{};
      final activeReward = (m['paytrackActiveReward'] as num?)?.toInt();
      setRewardTheme(activeReward);
      final raw = (m['name'] ?? '') as String;
      final fullName = raw.isNotEmpty
          ? raw
          : (Db.user.displayName ?? t('Pengguna'));
      final bal = (m['balance'] ?? 0) as num;
      return withTx((txs) {
        num inc = 0, out = 0;
        for (final x in txs) {
          if (x.isIn) {
            inc += x.amount;
          } else {
            out += x.amount;
          }
        }
        final now = DateTime.now();
        final streak = getStreakInfo(txs);
        final currentMonthTxs = txs
            .where((x) => x.date.year == now.year && x.date.month == now.month)
            .toList();
        final monthExpense = currentMonthTxs
            .where((x) => !x.isIn)
            .fold<num>(0, (a, b) => a + b.amount);
        final monthIncome = currentMonthTxs
            .where((x) => x.isIn)
            .fold<num>(0, (a, b) => a + b.amount);
        final monthKhilafCount = currentMonthTxs
            .where((x) => !x.isIn && x.mood == 'khilaf')
            .length;
        final health = calculateHealthScore(
          income: monthIncome,
          expense: monthExpense,
          balance: bal,
          txCount: currentMonthTxs.length,
        );

        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: currentThemeSeed,
            foregroundColor: Colors.white,
            elevation: 4,
            onPressed: () => go(context, const AddTxScreen()),
            icon: const Icon(Icons.add, size: 22),
            label: Text(
              t('Catat Transaksi'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          body: ListView(
            padding: EdgeInsets.zero,
            children: [
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: primaryGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(28),
                  ),
                ),
                padding: EdgeInsets.fromLTRB(
                  20,
                  MediaQuery.of(context).padding.top + 16,
                  20,
                  20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        RewardedAvatar(
                          photo: m['photo'] as String?,
                          name: fullName,
                          radius: 22,
                          activeReward: (m['paytrackActiveReward'] as num?)
                              ?.toInt(),
                          forceFrame:
                              (m['paytrackFrameActive'] ?? true) &&
                              (((m['paytrackActiveReward'] as num?)?.toInt() ??
                                          0) >=
                                      2 ||
                                  ((m['paytrackClaimedRewards'] as List?)
                                          ?.contains(2) ??
                                      false)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('Halo, {n} 👋', {
                                  'n': fullName.split(' ').first,
                                }),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (activeReward != null && activeReward >= 2)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 3,
                                    bottom: 2,
                                  ),
                                  child: ActiveRewardBadge(
                                    level: activeReward,
                                    isCompact: true,
                                  ),
                                ),
                              Text(
                                streak.isAtRisk
                                    ? '⚠️ Catat hari ini agar streak ${streak.count} hari terjaga!'
                                    : (streak.count > 0
                                          ? '🔥 Streak ${streak.count} hari aktif!'
                                          : t(
                                              'Semangat mengatur keuangan hari ini!',
                                            )),
                                style: TextStyle(
                                  color: streak.isAtRisk
                                      ? const Color(0xFFFFD166)
                                      : Colors.white70,
                                  fontSize: 12,
                                  fontWeight: streak.isAtRisk
                                      ? FontWeight.w700
                                      : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: () => go(context, const MisiScreen()),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: streak.count > 0
                                  ? const Color(0xFFEF4444).withAlpha(55)
                                  : Colors.white12,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: streak.count > 0
                                    ? const Color(0xFFFF8B7D)
                                    : Colors.white24,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  streak.count > 0 ? '🔥' : '❄️',
                                  style: const TextStyle(fontSize: 14),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${streak.count}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.notifications_none,
                            color: Color(0xFFFFD166),
                          ),
                          onPressed: () => go(context, const ReminderScreen()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                t('Saldo Saat Ini'),
                                style: const TextStyle(
                                  color: kDark,
                                  fontSize: 12,
                                ),
                              ),
                              const Spacer(),
                              InkWell(
                                onTap: () => setState(() => hide = !hide),
                                child: Icon(
                                  hide
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                  color: kBlue,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            hide ? 'Rp ••••••••' : rp(bal),
                            style: TextStyle(
                              color: bal < 0 ? kRed : kDark,
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(40),
                                  ),
                                  onPressed: () => showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (_) => const BalanceSheet(),
                                  ),
                                  icon: const Icon(Icons.add, size: 18),
                                  label: Text(t('Tambah Pemasukan')),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size.fromHeight(40),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  onPressed: () =>
                                      go(context, const SaldoScreen()),
                                  icon: const Icon(Icons.history, size: 18),
                                  label: Text(t('Riwayat Saldo')),
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              t(
                                'Saldo otomatis bertambah saat pemasukan dan berkurang saat pengeluaran.',
                              ),
                              style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                          const Divider(height: 22),
                          Row(
                            children: [
                              Expanded(
                                child: mini(
                                  kGreen,
                                  Icons.arrow_downward,
                                  t('Total Pemasukan'),
                                  inc,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: mini(
                                  kRed,
                                  Icons.arrow_upward,
                                  t('Total Pengeluaran'),
                                  out,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    qs(Db.col('reminders').where('done', isEqualTo: false), (
                      docs,
                    ) {
                      final today0 = DateTime(now.year, now.month, now.day);
                      int daysTo(QDoc d) {
                        final due = (d.data()['due'] as Timestamp).toDate();
                        return DateTime(
                          due.year,
                          due.month,
                          due.day,
                        ).difference(today0).inDays;
                      }

                      final soonDocs =
                          docs.where((d) => daysTo(d) <= 7).toList()
                            ..sort((x, y) => daysTo(x).compareTo(daysTo(y)));
                      var sub = t('Tidak ada tagihan dekat');
                      var col = kBlue;
                      if (soonDocs.isNotEmpty) {
                        final first = soonDocs.first;
                        final dd = daysTo(first);
                        final nm = ((first.data()['name'] ?? '') as String)
                            .trim();
                        sub = dd < 0
                            ? t('{name} terlambat {n} hari', {
                                'name': nm,
                                'n': -dd,
                              })
                            : dd == 0
                            ? t('{name} jatuh tempo hari ini', {'name': nm})
                            : dd == 1
                            ? t('{name} jatuh tempo besok', {'name': nm})
                            : t('{name} jatuh tempo {n} hari lagi', {
                                'name': nm,
                                'n': dd,
                              });
                        if (soonDocs.length > 1) {
                          sub +=
                              ' · ${t('+{k} tagihan lain', {'k': soonDocs.length - 1})}';
                        }
                        col = dd <= 1 ? kRed : kAmber;
                      }
                      return _banner(
                        Icons.notifications_active,
                        col,
                        t('Pengingat Pembayaran'),
                        sub,
                        () => go(context, const ReminderScreen()),
                      );
                    }),
                    qs(Db.col('targets').where('done', isEqualTo: false), (
                      docs,
                    ) {
                      final missDocs = docs
                          .where(
                            (d) => !savedThisPeriod(
                              (d.data()['freq'] ?? 'daily') as String,
                              (d.data()['lastDepositAt'] as Timestamp?)
                                  ?.toDate(),
                            ),
                          )
                          .toList();
                      final miss = missDocs.length;
                      final missName = miss > 0
                          ? ((missDocs.first.data()['name'] ?? '') as String)
                                .trim()
                          : '';
                      if (docs.isEmpty) return const SizedBox.shrink();
                      return _banner(
                        miss > 0
                            ? Icons.account_balance_wallet_outlined
                            : Icons.check_circle_outline,
                        miss > 0 ? kRed : kGreen,
                        t('Target Tabungan'),
                        miss == 0
                            ? t('Semua tabungan periode ini sudah dicatat')
                            : miss == 1
                            ? t('{name} belum dicatat tabungannya', {
                                'name': missName,
                              })
                            : t(
                                '{name} dan {k} target lain belum dicatat tabungannya',
                                {'name': missName, 'k': miss - 1},
                              ),
                        () => tabNotifier.value = 3,
                      );
                    }),
                    // Uang aman dipakai: estimasi sederhana dari saldo dan sisa hari bulan ini.
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFE8F3FF), Color(0xFFF5FAFF)],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: kBlue.withAlpha(35)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: kBlue.withAlpha(20),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.account_balance_wallet_outlined,
                              color: kBlue,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Uang Aman Dipakai Hari Ini',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: kDark,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  rp(
                                    (bal > 0 ? bal : 0) /
                                        (DateTime(
                                              now.year,
                                              now.month + 1,
                                              0,
                                            ).day -
                                            now.day +
                                            1),
                                  ),
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    color: kBlue,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                const Text(
                                  'Estimasi dari saldo yang kamu atur dan sisa hari bulan ini. Sisihkan dulu uang untuk tagihan dan tabungan.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF52627A),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    HealthScoreCard(health: health),
                    FunExpenseCard(
                      monthExpense: monthExpense,
                      khilafCount: monthKhilafCount,
                    ),
                    _banner(
                      Icons.military_tech_outlined,
                      kBlue,
                      'Misi & Lencana',
                      streak.count > 0
                          ? '🔥 Streak ${streak.count} hari · Kumpulkan XP dan buka lencana!'
                          : 'Selesaikan misi harian & buka lencana pencapaian.',
                      () => go(context, const MisiScreen()),
                    ),
                    // Ruang di bawah agar kartu terakhir tidak tertutup tombol Catat Transaksi.
                    const SizedBox(height: 90),
                  ],
                ),
              ),
            ],
          ),
        );
      });
    },
  );
}

// Ubah saldo (berdiri sendiri)
class BalanceSheet extends StatefulWidget {
  const BalanceSheet({super.key});
  @override
  State<BalanceSheet> createState() => _BalanceState();
}

class _BalanceState extends State<BalanceSheet> {
  int mode = 0;
  final amount = TextEditingController(), note = TextEditingController();
  bool busy = false;

  Future<void> save() async {
    if (busy) return;
    final v = parseNum(amount.text);
    if (v == null || v <= 0) return toast(context, t('Isi nominal yang valid'));
    setState(() => busy = true);
    try {
      // Mode "Kurangi Saldo": nominal tidak boleh melebihi saldo.
      if (mode == 1) {
        final bal = await Db.getBalance();
        if (v > bal) {
          if (mounted) {
            setState(() => busy = false);
            await showInsufficientBalance(context, bal, v);
          }
          return;
        }
      }
      await Db.changeBalance(mode == 0 ? v : -v, note.text.trim());
      if (mounted) Navigator.pop(context);
    } on InsufficientBalanceException catch (e) {
      if (mounted) {
        setState(() => busy = false);
        await showInsufficientBalance(context, e.balance, e.needed);
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, '${t('Gagal menyimpan')}: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      20,
      20,
      MediaQuery.of(context).viewInsets.bottom + 20,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('Tambah Pemasukan / Saldo'),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        const SizedBox(height: 12),
        Seg(
          [t('Tambah Pemasukan'), t('Kurangi Saldo')],
          mode,
          (i) => setState(() => mode = i),
          colors: const [kGreen, kRed],
        ),
        lbl('Nominal'),
        AppField(amount, '100000', prefix: 'Rp ', type: TextInputType.number),
        lbl('Catatan (opsional)'),
        AppField(note, 'Contoh: Uang saku bulan ini'),
        const SizedBox(height: 16),
        ElevatedButton(onPressed: busy ? null : save, child: Text(t('Simpan'))),
      ],
    ),
  );
}

class SaldoScreen extends StatelessWidget {
  const SaldoScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(t('Riwayat Saldo')),
      actions: [
        IconButton(
          tooltip: t('Sinkronkan Saldo'),
          icon: const Icon(Icons.sync),
          onPressed: () async {
            final newBal = await Db.syncBalanceWithTransactions();
            if (context.mounted) {
              toast(
                context,
                'Saldo disinkronkan dengan total transaksi: ${rp(newBal)}',
              );
            }
          },
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton(
      backgroundColor: kBlue,
      foregroundColor: Colors.white,
      onPressed: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (_) => const BalanceSheet(),
      ),
      child: const Icon(Icons.add),
    ),
    body: qs(Db.col('balance_logs').orderBy('date', descending: true), (docs) {
      if (docs.isEmpty) {
        return Center(child: Text(t('Belum ada riwayat saldo')));
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
        children: [
          for (final d in docs)
            Builder(
              builder: (_) {
                final a = (d.data()['amount'] ?? 0) as num;
                final note = (d.data()['note'] ?? '') as String;
                return Box(
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: (a >= 0 ? kGreen : kRed).withAlpha(30),
                        child: Icon(
                          a >= 0 ? Icons.add : Icons.remove,
                          color: a >= 0 ? kGreen : kRed,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a >= 0 ? t('Tambah Saldo') : t('Kurangi Saldo'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              note.isEmpty
                                  ? tglJam(
                                      (d.data()['date'] as Timestamp).toDate(),
                                    )
                                  : '$note • ${tglJam((d.data()['date'] as Timestamp).toDate())}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${a >= 0 ? '+' : '-'} ${rp(a.abs())}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: a >= 0 ? kGreen : kRed,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      );
    }),
  );
}

// Riwayat Transaksi
class RiwayatScreen extends StatefulWidget {
  const RiwayatScreen({super.key});
  @override
  State<RiwayatScreen> createState() => _RiwayatState();
}

class _RiwayatState extends State<RiwayatScreen> {
  String q = '';
  int f = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Riwayat Transaksi'))),
    body: withTx((all) {
      final list = all.where((x) {
        if (f == 1 && !x.isIn) return false;
        if (f == 2 && x.isIn) return false;
        final s = q.toLowerCase();
        return s.isEmpty ||
            x.cat.toLowerCase().contains(s) ||
            t(x.cat).toLowerCase().contains(s) ||
            x.note.toLowerCase().contains(s);
      }).toList();
      final labels = [t('Semua'), t('Pemasukan'), t('Pengeluaran')];
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => q = v),
              decoration: InputDecoration(
                hintText: t('Cari transaksi...'),
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(labels[i]),
                      selected: f == i,
                      onSelected: (_) => setState(() => f = i),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(child: Text(t('Belum ada transaksi')))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    children: [
                      for (final x in list)
                        Box(
                          onTap: () => go(context, DetailScreen(x)),
                          child: Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: catOf(
                                  x.cat,
                                  x.isIn,
                                ).$2.withAlpha(35),
                                child: Icon(
                                  catOf(x.cat, x.isIn).$1,
                                  color: catOf(x.cat, x.isIn).$2,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        Text(
                                          t(x.cat),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (x.mood != null &&
                                            moodOf(x.mood) != null) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: moodOf(
                                                x.mood,
                                              )!.$3.withAlpha(25),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              '${moodOf(x.mood)!.$2} ${t(moodOf(x.mood)!.$1)}',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: moodOf(x.mood)!.$3,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    Text(
                                      '${x.isIn ? t('Pemasukan') : t('Pengeluaran')} • ${tgl(x.date)}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${x.isIn ? '+' : '-'} ${rp(x.amount)}',
                                maxLines: 1,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: x.isIn ? kGreen : kRed,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      );
    }),
  );
}

// Detail Transaksi
class DetailScreen extends StatelessWidget {
  final Tx tx;
  const DetailScreen(this.tx, {super.key});
  Widget row(IconData i, String l, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Icon(i, size: 20, color: kBlue),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l, style: const TextStyle(fontSize: 11)),
              Text(
                v.isEmpty ? '-' : v,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final (ic, col) = catOf(tx.cat, tx.isIn);
    return Scaffold(
      appBar: AppBar(title: Text(t('Detail Transaksi'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: CircleAvatar(
              radius: 34,
              backgroundColor: col.withAlpha(35),
              child: Icon(ic, size: 34, color: col),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              t(tx.cat),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          Center(
            child: Text(
              '${tx.isIn ? '+' : '-'} ${rp(tx.amount)}',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: tx.isIn ? kGreen : kRed,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Box(
            child: Column(
              children: [
                row(Icons.category_outlined, t('Kategori'), t(tx.cat)),
                row(
                  Icons.swap_vert,
                  t('Jenis'),
                  tx.isIn ? t('Pemasukan') : t('Pengeluaran'),
                ),
                if (tx.mood != null && moodOf(tx.mood) != null)
                  row(
                    Icons.sentiment_satisfied_alt,
                    t('Mood / Perasaan'),
                    '${moodOf(tx.mood)!.$2} ${t(moodOf(tx.mood)!.$1)}',
                  ),
                row(
                  Icons.calendar_today_outlined,
                  t('Tanggal'),
                  tglLong(tx.date),
                ),
                row(Icons.notes, t('Catatan'), tx.note),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => AddTxScreen(edit: tx)),
                    );
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(t('Edit')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: kRed),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (dctx) => AlertDialog(
                        title: Text(t('Hapus transaksi?')),
                        content: Text(
                          t('Data yang dihapus tidak dapat dikembalikan.'),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dctx, false),
                            child: Text(t('Batal')),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(dctx, true),
                            child: Text(t('Hapus')),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await Db.deleteTransaction(tx);
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                  child: Text(t('Hapus')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// Tambah / Edit Transaksi
class AddTxScreen extends StatefulWidget {
  final Tx? edit;
  const AddTxScreen({super.key, this.edit});
  @override
  State<AddTxScreen> createState() => _AddTxState();
}

class _AddTxState extends State<AddTxScreen> {
  bool inc = false, busy = false;
  final amount = TextEditingController(), note = TextEditingController();
  String? cat;
  String? mood;
  DateTime date = DateTime.now();
  List<String> custom = [];

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      inc = e.isIn;
      amount.text = e.amount.toInt().toString();
      note.text = e.note;
      cat = e.cat;
      date = e.date;
      mood = e.mood;
    }
    Db.me.get().then((d) {
      if (mounted) {
        setState(
          () => custom = List<String>.from(d.data()?['customCats'] ?? []),
        );
      }
    });
  }

  List<String> get cats => inc
      ? kInc.keys.toList()
      : [...kExp.keys.where((k) => k != 'Lainnya'), ...custom, 'Lainnya'];

  Future<void> save() async {
    final amt = parseNum(amount.text);
    if (amt == null || amt <= 0 || cat == null) {
      toast(context, t('Lengkapi nominal dan kategori'));
      return;
    }
    if (busy) return;
    setState(() => busy = true);

    // Cek saldo: pengeluaran (atau hasil edit) tidak boleh membuat saldo minus.
    try {
      final bal = await Db.getBalance();
      final e = widget.edit;
      final newDelta = inc ? amt : -amt;
      final oldDelta = e == null ? 0 : (e.isIn ? e.amount : -e.amount);
      final adj = newDelta - oldDelta;
      if (adj < 0 && bal + adj < 0) {
        if (mounted) {
          setState(() => busy = false);
          await showInsufficientBalance(context, bal, -adj);
        }
        return;
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, '${t('Gagal menyimpan')}: $e');
      }
      return;
    }

    final data = {
      'type': inc ? 'pemasukan' : 'pengeluaran',
      'amount': amt,
      'category': cat,
      'note': note.text.trim(),
      'date': Timestamp.fromDate(date),
      'mood': mood,
    };
    try {
      if (widget.edit != null) {
        await Db.updateTransaction(widget.edit!.id, data, widget.edit!);
        if (mounted) Navigator.pop(context);
        return;
      }
      await Db.addTransaction(data);
    } on InsufficientBalanceException catch (e) {
      if (mounted) {
        setState(() => busy = false);
        await showInsufficientBalance(context, e.balance, e.needed);
      }
      return;
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, '${t('Gagal menyimpan')}: $e');
      }
      return;
    }
    if (!mounted) return;
    setState(() => busy = false);
    final r = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircleAvatar(
              radius: 30,
              backgroundColor: kGreen,
              child: Icon(Icons.check, color: Colors.white, size: 34),
            ),
            const SizedBox(height: 14),
            Text(
              t('Transaksi berhasil dicatat!'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              rp(amt),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: kBlue,
              ),
            ),
            Text(t(cat!)),
            if (mood != null && moodOf(mood) != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: moodOf(mood)!.$3.withAlpha(25),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${moodOf(mood)!.$2} ${t(moodOf(mood)!.$1)}',
                  style: TextStyle(
                    color: moodOf(mood)!.$3,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.orange.withAlpha(20),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('🔥', style: TextStyle(fontSize: 14)),
                  SizedBox(width: 4),
                  Text(
                    'Streak & Misi Harian Berprogres!',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFC2410C),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.pop(dctx, 'history'),
              child: Text(t('Lihat Riwayat')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dctx, 'again'),
              child: Text(t('Tambah Lagi')),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (r == 'history') {
      tabNotifier.value = 1;
      Navigator.pop(context);
    } else {
      amount.clear();
      note.clear();
      setState(() {
        cat = null;
        mood = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.edit == null ? t('Tambah Transaksi') : t('Edit Transaksi'),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Seg(
          [t('Pemasukan'), t('Pengeluaran')],
          inc ? 0 : 1,
          (i) => setState(() {
            inc = i == 0;
            cat = null;
            mood =
                null; // pilihan pemasukan dan pengeluaran tidak boleh tertukar
          }),
          colors: const [kGreen, kRed],
        ),
        lbl('Jumlah Nominal'),
        AppField(amount, '250000', prefix: 'Rp ', type: TextInputType.number),
        lbl('Kategori'),
        DropdownButtonFormField<String>(
          initialValue: cats.contains(cat) ? cat : null,
          hint: Text(t('Pilih kategori')),
          items: [
            for (final c in cats) DropdownMenuItem(value: c, child: Text(t(c))),
          ],
          onChanged: (v) => setState(() => cat = v),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.category_outlined, size: 20),
          ),
        ),
        lbl(
          inc
              ? 'Sumber Pemasukan (Opsional)'
              : 'Mood & Perasaan Belanja (Opsional)',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in (inc ? kIncomeSources : kMoods).entries)
              ChoiceChip(
                label: Text('${entry.value.$2} ${t(entry.value.$1)}'),
                selected: mood == entry.key,
                selectedColor: entry.value.$3.withAlpha(45),
                side: BorderSide(
                  color: mood == entry.key
                      ? entry.value.$3
                      : Colors.grey.withAlpha(60),
                ),
                onSelected: (sel) =>
                    setState(() => mood = sel ? entry.key : null),
              ),
          ],
        ),
        lbl('Tanggal'),
        DateTile(date, (d) => setState(() => date = d)),
        lbl('Catatan (opsional)'),
        AppField(note, 'Contoh: Uang saku bulan ini...', lines: 3),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: busy ? null : save,
          child: busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(t('Simpan')),
        ),
      ],
    ),
  );
}

// Kategori Pengeluaran
class KategoriScreen extends StatelessWidget {
  const KategoriScreen({super.key});

  Future<void> remove(BuildContext context, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text('Hapus kategori "$name"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: Text(t('Batal')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dctx, true),
            child: Text(t('Hapus')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await Db.me.set({
        'customCats': FieldValue.arrayRemove([name]),
      }, SetOptions(merge: true));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Kategori Pengeluaran'))),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: Db.me.snapshots(),
      builder: (c, s) {
        final custom = List<String>.from(s.data?.data()?['customCats'] ?? []);
        final names = [
          ...kExp.keys.where((k) => k != 'Lainnya'),
          ...custom,
          'Lainnya',
        ];
        return withTx((txs) {
          final tot = <String, num>{};
          for (final x in txs.where((x) => !x.isIn)) {
            tot[x.cat] = (tot[x.cat] ?? 0) + x.amount;
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final n in names)
                Box(
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: catOf(n, false).$2.withAlpha(35),
                        child: Icon(
                          catOf(n, false).$1,
                          color: catOf(n, false).$2,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          t(n),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        rp(tot[n] ?? 0),
                        style: const TextStyle(fontSize: 12),
                      ),
                      if (custom.contains(n))
                        IconButton(
                          tooltip: t('Hapus'),
                          icon: const Icon(
                            Icons.delete_outline,
                            color: kRed,
                            size: 20,
                          ),
                          onPressed: () => remove(context, n),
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
}
