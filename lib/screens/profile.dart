import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme.dart';
import '../data.dart';
import '../l10n.dart';
import '../notif.dart';
import 'auth.dart';
import 'shell.dart';

Future<bool> _confirm(BuildContext c, String title, {String? body}) async =>
    await showDialog<bool>(
      context: c,
      builder: (dctx) => AlertDialog(
        title: Text(title),
        content: body == null ? null : Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx, false),
            child: Text(t('Batal')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dctx, true),
            child: Text(t('Ya')),
          ),
        ],
      ),
    ) ??
    false;

Future<String?> askPassword(BuildContext c, String title) {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: c,
    builder: (dctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 16)),
      content: AppField(ctrl, 'Password', icon: Icons.lock_outline, pass: true),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dctx),
          child: Text(t('Batal')),
        ),
        TextButton(
          onPressed: () =>
              Navigator.pop(dctx, ctrl.text.isEmpty ? null : ctrl.text),
          child: Text(t('Lanjut')),
        ),
      ],
    ),
  );
}

// Profil
class ProfilScreen extends StatelessWidget {
  const ProfilScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Profil'))),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: Db.me.snapshots(),
      builder: (c, s) {
        final m = s.data?.data() ?? <String, dynamic>{};
        final raw = (m['name'] ?? '') as String;
        final name = raw.isNotEmpty
            ? raw
            : (Db.user.displayName ?? t('Pengguna'));
        final rows = <(IconData, String, VoidCallback)>[
          (
            Icons.edit_outlined,
            t('Edit Profil'),
            () => go(context, const EditProfilScreen()),
          ),
          (
            Icons.category_outlined,
            t('Kategori Pengeluaran'),
            () => go(context, const KategoriScreen()),
          ),
          (
            Icons.notifications_none,
            t('Notifikasi'),
            () => go(context, const NotifikasiScreen()),
          ),
          (
            Icons.settings_outlined,
            t('Pengaturan'),
            () => go(context, const PengaturanScreen()),
          ),
          (
            Icons.info_outline,
            t('Tentang Aplikasi'),
            () => go(context, const TentangScreen()),
          ),
        ];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: RewardedAvatar(
                photo: m['photo'] as String?,
                name: name,
                activeReward: (m['paytrackActiveReward'] as num?)?.toInt(),
                forceFrame:
                    (m['paytrackFrameActive'] ?? true) &&
                    (((m['paytrackActiveReward'] as num?)?.toInt() ?? 0) >= 2 ||
                        ((m['paytrackClaimedRewards'] as List?)?.contains(2) ??
                            false)),
              ),
            ),
            if ([
              2,
              3,
              4,
              5,
            ].contains((m['paytrackActiveReward'] as num?)?.toInt())) ...[
              const SizedBox(height: 6),
              Center(
                child: ActiveRewardBadge(
                  level: (m['paytrackActiveReward'] as num).toInt(),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Center(
              child: Text(
                name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Center(
              child: Text(
                Db.user.email ?? '',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            if ((m['phone'] ?? '').toString().isNotEmpty)
              Center(
                child: Text(
                  '${m['phone']}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            const SizedBox(height: 16),
            const _LevelRewardsCard(),
            const SizedBox(height: 8),
            Box(
              pad: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final r in rows)
                    ListTile(
                      leading: Icon(r.$1, color: kBlue),
                      title: Text(r.$2),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: r.$3,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: kRed,
                side: const BorderSide(color: kRed),
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () async {
                if (await _confirm(context, t('Keluar dari akun?'))) {
                  await Notif.cancelAll();
                  _LevelRewardsCardState.resetSession();
                  setRewardTheme(null);
                  await FirebaseAuth.instance.signOut();
                  tabNotifier.value = 0;
                }
              },
              child: Text(t('Logout')),
            ),
          ],
        );
      },
    ),
  );
}

// Efek hadiah yang dipakai benar-benar terlihat pada profil.
class RewardedAvatar extends StatelessWidget {
  final String? photo;
  final String name;
  final int? activeReward;
  final double radius;
  final bool? forceFrame;
  const RewardedAvatar({
    super.key,
    required this.photo,
    required this.name,
    required this.activeReward,
    this.radius = 44,
    this.forceFrame,
  });

  @override
  Widget build(BuildContext context) {
    // Pengguna level 2 ke atas atau yang mengaktifkan bingkai tetap memakai bingkai emasnya
    final hasFrame = forceFrame ?? (activeReward != null && activeReward! >= 2);
    final color = hasFrame ? const Color(0xFFFFD166) : kBlue;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: EdgeInsets.all(hasFrame ? (radius >= 50 ? 6 : 5) : 0),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: hasFrame
            ? const LinearGradient(
                colors: [
                  Color(0xFFFFD166),
                  Color(0xFFFF9F1C),
                  Color(0xFFFFD166),
                ],
              )
            : null,
        border: hasFrame
            ? null
            : Border.all(color: color.withAlpha(70), width: 2),
        boxShadow: hasFrame
            ? [
                BoxShadow(
                  color: const Color(0xFFFFB703).withAlpha(90),
                  blurRadius: 14,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Avatar(photo: photo, name: name, radius: radius),
          if (hasFrame)
            Positioned(
              right: -1,
              bottom: -1,
              child: CircleAvatar(
                radius: radius >= 50 ? 15 : 13,
                backgroundColor: activeReward == 3
                    ? const Color(0xFFC084FC)
                    : (activeReward == 5
                          ? const Color(0xFFFFD166)
                          : const Color(0xFFFFD166)),
                child: Icon(
                  activeReward == 3
                      ? Icons.auto_awesome
                      : (activeReward == 5
                            ? Icons.military_tech
                            : Icons.workspace_premium),
                  size: radius >= 50 ? 18 : 16,
                  color: activeReward == 3
                      ? const Color(0xFF581C87)
                      : (activeReward == 5
                            ? const Color(0xFF704B00)
                            : const Color(0xFF704B00)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ActiveRewardBadge extends StatelessWidget {
  final int level;
  final bool isCompact;
  const ActiveRewardBadge({
    super.key,
    required this.level,
    this.isCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (label, icon, bg, border, fg) = switch (level) {
      2 => (
        'Penjaga Keuangan',
        Icons.shield_outlined,
        const Color(0xFFE0F2FE),
        const Color(0xFF0284C7),
        const Color(0xFF0369A1),
      ),
      3 => (
        'Ahli Anggaran',
        Icons.auto_awesome,
        const Color(0xFFF3E8FF),
        const Color(0xFF9333EA),
        const Color(0xFF7E22CE),
      ),
      4 => (
        'Ahli Keuangan',
        Icons.workspace_premium,
        const Color(0xFFEAF5FF),
        kBlue,
        kBlue,
      ),
      5 => (
        'Legenda PayTrack',
        Icons.military_tech,
        const Color(0xFFFFF0C2),
        const Color(0xFFE6A700),
        const Color(0xFF805600),
      ),
      _ => (
        'Pemula Keuangan',
        Icons.stars_outlined,
        const Color(0xFFF1F5F9),
        const Color(0xFF64748B),
        const Color(0xFF475569),
      ),
    };

    if (isCompact) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: fg,
                fontSize: 10.5,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: border, width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: fg,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

// XP, level, hadiah virtual, dan pemberitahuan saat level meningkat.
class _LevelRewardsCard extends StatefulWidget {
  const _LevelRewardsCard();
  @override
  State<_LevelRewardsCard> createState() => _LevelRewardsCardState();
}

class _LevelRewardsCardState extends State<_LevelRewardsCard> {
  // Level yang sudah pernah ditampilkan disimpan permanen (HP dan akun),
  // jadi tidak ada keadaan sesi yang perlu direset saat logout.
  static void resetSession() {}

  bool _checkingLevel = false;
  bool _dialogOpen = false;
  bool _expanded = false;

  int _levelFor(int xp) => levelFor(xp);

  int _floorFor(int level) => levelFloor(level);

  int _nextFor(int level) => levelNext(level);

  String _levelName(int level) => levelName(level);

  Map<String, dynamic> _reward(int level) => switch (level) {
    2 => {
      'name': 'Bingkai Profil Penjaga Keuangan',
      'icon': Icons.crop_square_rounded,
    },
    3 => {
      'name': 'Lencana Ahli Anggaran & Tema Eksklusif',
      'icon': Icons.auto_awesome_rounded,
    },
    4 => {
      'name': 'Badge Ahli Keuangan',
      'icon': Icons.workspace_premium_outlined,
    },
    5 => {
      'name': 'Badge Legenda PayTrack',
      'icon': Icons.military_tech_outlined,
    },
    _ => {'name': 'Badge Pemula', 'icon': Icons.stars_outlined},
  };

  Future<void> _checkLevel(int level, Map<String, dynamic> profile) async {
    if (_checkingLevel) return;
    _checkingLevel = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'paytrackSeenLevel_${Db.user.uid}';
      final localSeen = prefs.getInt(key);
      final firestoreSeen = (profile['paytrackSeenLevel'] as num?)?.toInt();

      // Akun yang belum pernah mencatat level: simpan level sekarang sebagai
      // patokan awal tanpa memunculkan dialog.
      if (localSeen == null && firestoreSeen == null) {
        await prefs.setInt(key, level);
        try {
          await Db.me.set({
            'paytrackSeenLevel': level,
          }, SetOptions(merge: true));
        } catch (_) {}
        return;
      }

      final highestSeen = [
        localSeen ?? 0,
        firestoreSeen ?? 0,
      ].reduce((a, b) => a > b ? a : b);

      // Dialog hanya muncul untuk level yang BELUM pernah ditampilkan.
      // Level yang sudah tercatat tidak akan memunculkannya lagi, walau
      // aplikasi dibuka ulang atau data masih memuat.
      if (level > highestSeen) {
        await prefs.setInt(key, level);
        try {
          await Db.me.set({
            'paytrackSeenLevel': level,
          }, SetOptions(merge: true));
        } catch (_) {}

        if (mounted && !_dialogOpen) {
          _dialogOpen = true;
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!mounted) {
              _dialogOpen = false;
              return;
            }
            await showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                icon: const Icon(Icons.celebration, color: kBlue, size: 42),
                title: Text('Selamat! Level $level 🎉'),
                content: Text(
                  'Kamu naik ke level ${_levelName(level)}. Hadiah barumu sudah terbuka di bagian Hadiah Level.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Nanti'),
                  ),
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      // Pindah ke tab Profil dan buka daftar hadiah.
                      tabNotifier.value = 4;
                      if (mounted) setState(() => _expanded = true);
                    },
                    child: const Text('Lihat Hadiah'),
                  ),
                ],
              ),
            );
            _dialogOpen = false;
          });
        }
      }
    } catch (_) {
      // Fitur pencapaian tidak boleh mengganggu halaman profil bila jaringan gagal.
    } finally {
      _checkingLevel = false;
    }
  }

  Future<void> _claim(int level, Set<int> claimed) async {
    if (claimed.contains(level)) return;
    try {
      await Db.me.set({
        'paytrackClaimedRewards': FieldValue.arrayUnion([level]),
      }, SetOptions(merge: true));
      if (mounted) {
        final useNow = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.card_giftcard, color: kBlue, size: 42),
            title: const Text('Hadiah berhasil diklaim! 🎉'),
            content: Text(
              '${_reward(level)['name']} sudah masuk ke koleksi hadiahmu. Mau langsung menggunakannya?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Simpan dulu'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Gunakan sekarang'),
              ),
            ],
          ),
        );
        if (useNow == true) {
          await Db.me.set({
            'paytrackActiveReward': level,
          }, SetOptions(merge: true));
          setRewardTheme(level);
          if (mounted)
            toast(context, '${_reward(level)['name']} berhasil dipakai! ✨');
        } else if (useNow == false && mounted) {
          toast(
            context,
            'Hadiah disimpan di koleksi. Kamu bisa menggunakannya nanti.',
          );
        }
      }
    } catch (e) {
      if (mounted)
        toast(context, 'Hadiah gagal diklaim. Periksa koneksi internet.');
    }
  }

  @override
  Widget build(BuildContext context) => withTx((txs) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: Db.me.snapshots(),
      builder: (context, snap) {
        final profile = snap.data?.data() ?? <String, dynamic>{};
        final bonusXp = ((profile['bonusXp'] as num?)?.toInt() ?? 0);
        final xp = (txs.length * 5) + bonusXp;
        final level = _levelFor(xp);
        final floor = _floorFor(level);
        final next = _nextFor(level);
        final progress = level >= 5
            ? 1.0
            : ((xp - floor) / (next - floor)).clamp(0.0, 1.0).toDouble();
        final activeLevel = (profile['paytrackActiveReward'] as num?)?.toInt();
        setRewardTheme(activeLevel);
        // Tunggu data profil termuat agar XP bonus tidak terhitung 0 sesaat.
        if (snap.hasData) _checkLevel(level, profile);
        final claimed =
            ((profile['paytrackClaimedRewards'] as List?) ?? const [])
                .whereType<num>()
                .map((v) => v.toInt())
                .toSet();
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF287BFA), Color(0xFF1247AE)],
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: kBlue.withAlpha(35),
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
                  const CircleAvatar(
                    backgroundColor: Color(0x33FFFFFF),
                    child: Icon(Icons.emoji_events, color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Perjalanan Finansialmu',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                        Text(
                          'Level $level · ${_levelName(level)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '$xp XP',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 21,
                        ),
                      ),
                      const Text(
                        'Poin',
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: Colors.white30,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFFFFD166),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                level >= 5
                    ? 'Level tertinggi tercapai! Terus jaga kebiasaan baikmu.'
                    : '${next - xp} XP lagi menuju level berikutnya',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: 14),
              InkWell(
                onTap: () => setState(() => _expanded = !_expanded),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'HADIAH LEVEL',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white24,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${claimed.length}/4 Terbuka',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Text(
                            _expanded ? 'Tutup' : 'Buka Hadiah',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                          Icon(
                            _expanded
                                ? Icons.keyboard_arrow_up
                                : Icons.keyboard_arrow_down,
                            color: Colors.white,
                            size: 22,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (_expanded) ...[
                const SizedBox(height: 8),
                for (final l in [2, 3, 4, 5]) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(l <= level ? 35 : 15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _reward(l)['icon'] as IconData,
                          color: l <= level
                              ? const Color(0xFFFFD166)
                              : Colors.white54,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Level $l · ${_reward(l)['name']}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                l > level
                                    ? 'Terkunci · butuh Level $l'
                                    : (claimed.contains(l)
                                          ? (l == 2
                                                ? ((profile['paytrackFrameActive'] ??
                                                          true)
                                                      ? 'Sedang digunakan ✓'
                                                      : 'Disimpan di koleksi · siap dipakai')
                                                : ((profile['paytrackActiveReward']
                                                                  as num?)
                                                              ?.toInt() ==
                                                          l
                                                      ? 'Sedang digunakan ✓'
                                                      : 'Sudah diklaim · bisa dipilih nanti'))
                                          : 'Terbuka, siap diklaim'),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (l <= level)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white70),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              minimumSize: const Size(70, 34),
                            ),
                            onPressed: claimed.contains(l)
                                ? () async {
                                    try {
                                      if (l == 2) {
                                        final frameOn =
                                            profile['paytrackFrameActive'] ??
                                            true;
                                        await Db.me.set({
                                          'paytrackFrameActive': !frameOn,
                                        }, SetOptions(merge: true));
                                        if (mounted) {
                                          toast(
                                            context,
                                            !frameOn
                                                ? 'Bingkai Profil Penjaga Keuangan aktif.'
                                                : 'Bingkai profil dinonaktifkan.',
                                          );
                                        }
                                        return;
                                      }
                                      final active =
                                          (profile['paytrackActiveReward']
                                                  as num?)
                                              ?.toInt() ==
                                          l;
                                      if (active) {
                                        await Db.me.set({
                                          'paytrackActiveReward':
                                              FieldValue.delete(),
                                        }, SetOptions(merge: true));
                                        setRewardTheme(null);
                                        if (mounted)
                                          toast(
                                            context,
                                            'Lencana & Hadiah dinonaktifkan.',
                                          );
                                      } else {
                                        await Db.me.set({
                                          'paytrackActiveReward': l,
                                        }, SetOptions(merge: true));
                                        setRewardTheme(l);
                                        if (mounted)
                                          toast(
                                            context,
                                            '${_reward(l)['name']} berhasil dipakai! ✨',
                                          );
                                      }
                                    } catch (e) {
                                      if (mounted)
                                        toast(
                                          context,
                                          'Gagal mengubah hadiah: $e',
                                        );
                                    }
                                  }
                                : () => _claim(l, claimed),
                            child: Text(
                              claimed.contains(l)
                                  ? (l == 2
                                        ? ((profile['paytrackFrameActive'] ??
                                                  true)
                                              ? 'Nonaktifkan'
                                              : 'Pakai')
                                        : (((profile['paytrackActiveReward']
                                                          as num?)
                                                      ?.toInt() ==
                                                  l)
                                              ? 'Nonaktifkan'
                                              : 'Pakai'))
                                  : 'Klaim',
                              style: const TextStyle(fontSize: 12),
                            ),
                          )
                        else
                          const Icon(
                            Icons.lock_outline,
                            color: Colors.white54,
                            size: 18,
                          ),
                      ],
                    ),
                  ),
                ],
              ],
              const Text(
                'XP dihitung dari transaksi tersimpan (5 XP per transaksi).',
                style: TextStyle(color: Colors.white70, fontSize: 10),
              ),
            ],
          ),
        );
      },
    );
  });
}

// Edit Profil: nama, email, nomor HP, foto
class EditProfilScreen extends StatefulWidget {
  const EditProfilScreen({super.key});
  @override
  State<EditProfilScreen> createState() => _EditProfilState();
}

class _EditProfilState extends State<EditProfilScreen> {
  final name = TextEditingController(), phone = TextEditingController();
  final email = TextEditingController(text: Db.user.email);
  final picker = ImagePicker();
  String? curPhoto, newPhoto;
  int? activeReward;
  bool removePhoto = false, busy = false;

  @override
  void initState() {
    super.initState();
    Db.me.get().then((d) {
      final m = d.data() ?? <String, dynamic>{};
      name.text = ((m['name'] ?? '') as String).isNotEmpty
          ? m['name'] as String
          : (Db.user.displayName ?? '');
      phone.text = (m['phone'] ?? '') as String;
      curPhoto = m['photo'] as String?;
      activeReward = (m['paytrackActiveReward'] as num?)?.toInt();
      if (mounted) setState(() {});
    });
  }

  String? get shownPhoto => removePhoto ? null : (newPhoto ?? curPhoto);

  Future<void> pick(ImageSource s) async {
    try {
      final x = await picker.pickImage(
        source: s,
        maxWidth: 480,
        maxHeight: 480,
        imageQuality: 70,
      );
      if (x == null) return;
      final b = await x.readAsBytes();
      if (mounted) {
        setState(() {
          newPhoto = base64Encode(b);
          removePhoto = false;
        });
      }
    } catch (e) {
      if (mounted) toast(context, '${t('Gagal mengambil foto')}: $e');
    }
  }

  void photoMenu() {
    showModalBottomSheet(
      context: context,
      builder: (sctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(t('Pilih dari Galeri')),
              onTap: () {
                Navigator.pop(sctx);
                pick(ImageSource.gallery);
              },
            ),
            if (!kIsWeb)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(t('Ambil Foto')),
                onTap: () {
                  Navigator.pop(sctx);
                  pick(ImageSource.camera);
                },
              ),
            if (shownPhoto != null)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: kRed),
                title: Text(
                  t('Hapus Foto Profil'),
                  style: const TextStyle(color: kRed),
                ),
                onTap: () {
                  Navigator.pop(sctx);
                  setState(() {
                    removePhoto = true;
                    newPhoto = null;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> save() async {
    if (busy) return;
    final nm = name.text.trim();
    final newMail = email.text.trim();
    if (nm.isEmpty) return toast(context, t('Nama wajib diisi'));
    if (!validEmail(newMail))
      return toast(context, t('Format email tidak valid'));
    setState(() => busy = true);
    try {
      final upd = <String, dynamic>{'name': nm, 'phone': phone.text.trim()};
      if (removePhoto) {
        upd['photo'] = FieldValue.delete();
      } else if (newPhoto != null) {
        upd['photo'] = newPhoto;
      }
      await Db.me.set(upd, SetOptions(merge: true));
      await Db.user.updateDisplayName(nm);
      var msg = t('Profil diperbarui');
      if (newMail != Db.user.email) {
        if (!mounted) return;
        final pw = await askPassword(
          context,
          t('Masukkan password untuk mengganti email'),
        );
        if (pw != null) {
          final u = Db.user;
          await u.reauthenticateWithCredential(
            EmailAuthProvider.credential(email: u.email!, password: pw),
          );
          await u.verifyBeforeUpdateEmail(newMail);
          msg = t(
            'Tautan verifikasi dikirim ke {e}. Email berubah setelah Anda memverifikasinya.',
            {'e': newMail},
          );
        }
      }
      if (!mounted) return;
      toast(context, msg);
      Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, authMsg(e));
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, '${t('Gagal menyimpan')}: $e');
      }
    }
  }

  Future<void> deleteAccount() async {
    if (!await _confirm(
      context,
      t('Hapus akun secara permanen?'),
      body: t(
        'Semua data (transaksi, target, pengingat, saldo) akan dihapus dan tidak dapat dikembalikan.',
      ),
    )) {
      return;
    }
    if (!mounted) return;
    final u = Db.user;
    // Akun yang hanya masuk lewat Google tidak punya password di PayTrack.
    final hasPassword = u.providerData.any((p) => p.providerId == 'password');
    String? pw;
    if (hasPassword) {
      pw = await askPassword(
        context,
        t('Masukkan password untuk menghapus akun'),
      );
      if (pw == null) return;
    }
    setState(() => busy = true);
    try {
      if (hasPassword) {
        await u.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: u.email!, password: pw!),
        );
      } else {
        final err = await reauthWithGoogle(u);
        if (err != null) {
          if (mounted) {
            setState(() => busy = false);
            if (err.isNotEmpty) toast(context, err);
          }
          return;
        }
      }
      await Notif.cancelAll();
      await Db.deleteAllData();
      await u.delete();
      tabNotifier.value = 0;
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, authMsg(e));
      }
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, '${t('Gagal menghapus akun')}: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Edit Profil'))),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: Stack(
            children: [
              GestureDetector(
                onTap: photoMenu,
                child: RewardedAvatar(
                  photo: shownPhoto,
                  name: name.text,
                  radius: 52,
                  activeReward: activeReward,
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: GestureDetector(
                  onTap: photoMenu,
                  child: const CircleAvatar(
                    radius: 17,
                    backgroundColor: kAmber,
                    child: Icon(Icons.photo_camera, size: 18, color: kDark),
                  ),
                ),
              ),
            ],
          ),
        ),
        Center(
          child: TextButton(onPressed: photoMenu, child: Text(t('Ganti Foto'))),
        ),
        lbl('Nama Lengkap'),
        AppField(
          name,
          'Nama Lengkap',
          icon: Icons.person_outline,
          onChanged: (_) => setState(() {}),
        ),
        lbl('Email'),
        AppField(
          email,
          'Email',
          icon: Icons.mail_outline,
          type: TextInputType.emailAddress,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, left: 4),
          child: Text(
            t('Mengganti email butuh verifikasi dari email baru.'),
            style: const TextStyle(fontSize: 11),
          ),
        ),
        lbl('Nomor HP'),
        AppField(
          phone,
          '0812-3456-7890',
          icon: Icons.phone_outlined,
          type: TextInputType.phone,
        ),
        const SizedBox(height: 24),
        ElevatedButton(onPressed: busy ? null : save, child: Text(t('Simpan'))),
        const SizedBox(height: 28),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: kRed,
            side: const BorderSide(color: kRed),
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: busy ? null : deleteAccount,
          icon: const Icon(Icons.delete_forever_outlined),
          label: Text(t('Hapus Akun')),
        ),
      ],
    ),
  );
}

// Ubah Password
class UbahPasswordScreen extends StatefulWidget {
  const UbahPasswordScreen({super.key});
  @override
  State<UbahPasswordScreen> createState() => _UbahPassState();
}

class _UbahPassState extends State<UbahPasswordScreen> {
  final old = TextEditingController(),
      nw = TextEditingController(),
      conf = TextEditingController();

  Future<void> save() async {
    if (nw.text.length < 6)
      return toast(context, t('Password baru minimal 6 karakter'));
    if (nw.text != conf.text)
      return toast(context, t('Konfirmasi password tidak sama'));
    try {
      final u = Db.user;
      await u.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: u.email!, password: old.text),
      );
      await u.updatePassword(nw.text);
      if (mounted) {
        toast(context, t('Password berhasil diubah'));
        Navigator.pop(context);
      }
    } on FirebaseAuthException {
      if (mounted)
        toast(context, t('Password lama salah atau gagal mengubah password'));
    }
  }

  // Akun yang hanya masuk lewat Google tidak punya password di PayTrack.
  bool get _hasPassword =>
      Db.user.providerData.any((p) => p.providerId == 'password');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Ubah Password'))),
    body: !_hasPassword
        ? ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 30),
              const Icon(Icons.verified_user_outlined, color: kBlue, size: 56),
              const SizedBox(height: 16),
              Text(
                t('Akunmu masuk lewat Google'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                t(
                  'Akun ini tidak memakai password PayTrack, jadi tidak ada yang perlu diubah di sini. Keamanan akunmu dikelola oleh Google.',
                ),
                textAlign: TextAlign.center,
              ),
            ],
          )
        : ListView(
            padding: const EdgeInsets.all(20),
            children: [
              AppField(old, 'Password Lama', pass: true),
              const SizedBox(height: 12),
              AppField(nw, 'Password Baru', pass: true),
              const SizedBox(height: 12),
              AppField(conf, 'Konfirmasi Password', pass: true),
              const SizedBox(height: 24),
              ElevatedButton(onPressed: save, child: Text(t('Simpan'))),
            ],
          ),
  );
}

// Notifikasi
class NotifikasiScreen extends StatelessWidget {
  const NotifikasiScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Notifikasi'))),
    body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: Db.me.snapshots(),
      builder: (c, s) {
        final n = Map<String, dynamic>.from(s.data?.data()?['notif'] ?? {});
        final items = {
          'reminder': t('Pengingat Pembayaran'),
          'target': t('Target Tabungan'),
          'daily': t('Pengingat Catat Transaksi'),
          'low': t('Saldo Menipis'),
        };
        final subs = {
          'daily': t('Setiap pukul 20.00 jika belum ada transaksi hari ini'),
          'low': t('Saat saldo turun di bawah Rp 50.000'),
        };
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Box(
              pad: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final e in items.entries)
                    SwitchListTile(
                      title: Text(e.value),
                      subtitle: subs[e.key] == null
                          ? null
                          : Text(
                              subs[e.key]!,
                              style: const TextStyle(fontSize: 12),
                            ),
                      value: n[e.key] ?? true,
                      onChanged: (v) async {
                        Notif.prefs[e.key] = v;
                        await Db.me.set({
                          'notif': {e.key: v},
                        }, SetOptions(merge: true));
                        Notif.syncAll();
                      },
                    ),
                ],
              ),
            ),
            if (Notif.ok) ...[
              const SizedBox(height: 6),
              ElevatedButton.icon(
                onPressed: () async {
                  await Notif.requestPermission();
                  await Notif.test();
                },
                icon: const Icon(Icons.notifications_active_outlined),
                label: Text(t('Kirim Notifikasi Uji')),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 10, left: 4, right: 4),
                child: Text(
                  t(
                    'Jika notifikasi tidak muncul tepat waktu, buka Pengaturan HP > Aplikasi > PayTrack > Baterai, lalu pilih "Tidak dibatasi".',
                  ),
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  t('Notifikasi hanya tersedia di aplikasi Android.'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        );
      },
    ),
  );
}

// Pengaturan: tampilan & bahasa
class PengaturanScreen extends StatelessWidget {
  const PengaturanScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Pengaturan'))),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        lbl('Mode Tampilan'),
        ValueListenableBuilder<ThemeMode>(
          valueListenable: themeMode,
          builder: (_, m, __) => Seg(
            [t('Terang'), t('Gelap')],
            m == ThemeMode.dark ? 1 : 0,
            (i) async {
              themeMode.value = i == 1 ? ThemeMode.dark : ThemeMode.light;
              (await SharedPreferences.getInstance()).setBool('dark', i == 1);
            },
          ),
        ),
        lbl('Bahasa'),
        DropdownButtonFormField<String>(
          value: langNotifier.value,
          items: const [
            DropdownMenuItem(value: 'id', child: Text('Indonesia')),
            DropdownMenuItem(value: 'en', child: Text('English')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            (await SharedPreferences.getInstance()).setString('lang', v);
            FirebaseAuth.instance.setLanguageCode(v);
            langNotifier.value = v;
            Notif.syncAll();
          },
        ),
        const SizedBox(height: 14),
        Box(
          pad: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.sync, color: kBlue),
                title: Text(t('Data & Sinkronisasi')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showDialog(
                  context: context,
                  builder: (dctx) => AlertDialog(
                    title: Text(t('Data & Sinkronisasi')),
                    content: Text(
                      t(
                        'Data Anda tersimpan otomatis di Cloud Firestore dan tersinkron di semua perangkat yang login dengan akun yang sama.',
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dctx),
                        child: Text(t('Tutup')),
                      ),
                    ],
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.shield_outlined, color: kBlue),
                title: Text(t('Keamanan')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => go(context, const UbahPasswordScreen()),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

// Tentang Aplikasi
class TentangScreen extends StatelessWidget {
  const TentangScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Tentang Aplikasi'))),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Image.asset('assets/logo.png', height: 120),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            t('Versi {v}', {'v': '1.1.0'}),
            style: const TextStyle(fontSize: 12),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          t(
            'PayTrack adalah aplikasi pengelola keuangan untuk membantu mahasiswa mencatat pemasukan, pengeluaran, menabung, dan mengingat pembayaran lebih mudah.',
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        Center(
          child: Text(
            t('Dikembangkan oleh Tim PayTrack'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 6),
        for (final n in [
          'Fitri Amalia (24312170)',
          'Perdi (24312212)',
          'Dafa Romadona (24312101)',
          'Ahmad Farid Hakim (24312130)',
          'Richard Orlando Nicholas (24312047)',
        ])
          Center(child: Text(n, style: const TextStyle(fontSize: 12))),
        const SizedBox(height: 16),
        Center(
          child: Text(
            '${t('Universitas Teknokrat Indonesia')}\n© 2026',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11),
          ),
        ),
      ],
    ),
  );
}
