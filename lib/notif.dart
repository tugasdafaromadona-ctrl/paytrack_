import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'data.dart';
import 'l10n.dart';
import 'theme.dart';

/// Notifikasi lokal (Android): pengingat pembayaran + pengingat menabung target.
class Notif {
  static final _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool get ok =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Pengaturan dari halaman Notifikasi (disimpan di Firestore).
  static final Map<String, bool> prefs = {
    'reminder': true,
    'target': true,
    'daily': true,
    'low': true,
  };

  static NotificationDetails _d(String ch, String chName) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          ch,
          chName,
          channelDescription: chName,
          importance: Importance.max,
          priority: Priority.high,
          icon: 'ic_stat_notify',
          category: AndroidNotificationCategory.reminder,
        ),
      );

  static Future<void> init() async {
    if (!ok || _ready) return;
    try {
      tzdata.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Jakarta'));
      await _p.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_notify'),
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notif.init gagal: $e');
    }
  }

  static Future<void> requestPermission() async {
    if (!ok) return;
    await init();
    try {
      await _p
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  // ID unik per dokumen (hash stabil, tidak bergantung String.hashCode)
  static int _h(String s) {
    var h = 0;
    for (final c in s.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return h;
  }

  static int _rid(String id, int k) =>
      (_h(id) & 0xffffff) * 32 + k; // pengingat: k 0..3
  static int _tid(String id, int k) =>
      1000000000 + (_h(id) & 0x7fffff) * 40 + k; // target: k 0..39

  static Future<void> _at(
    int id,
    DateTime when,
    String title,
    String body,
    NotificationDetails d,
  ) async {
    if (!when.isAfter(DateTime.now())) return;
    await _p.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(when, tz.local),
      notificationDetails: d,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  // ---------------- Pengingat pembayaran ----------------

  /// Jadwal: H-1 dan hari-H pada jam yang dipilih pengguna.
  static Future<void> scheduleReminder(
    String docId,
    String name,
    num amount,
    DateTime due, {
    int hour = 8,
    int minute = 0,
    bool immediate = true,
  }) async {
    if (!ok) return;
    await init();
    try {
      await cancelReminder(docId);
      if (prefs['reminder'] == false) return;
      final now = DateTime.now();
      final day = DateTime(due.year, due.month, due.day);
      final at = DateTime(day.year, day.month, day.day, hour, minute);
      final body = '$name • ${rp(amount)}';
      final d = _d('pembayaran', t('Pengingat Pembayaran'));
      await _at(
        _rid(docId, 0),
        at.subtract(const Duration(days: 1)),
        t('Besok jatuh tempo'),
        body,
        d,
      );
      if (at.isAfter(now)) {
        await _at(_rid(docId, 1), at, t('Jatuh tempo hari ini'), body, d);
      } else if (immediate && day == DateTime(now.year, now.month, now.day)) {
        await _at(
          _rid(docId, 1),
          now.add(const Duration(seconds: 5)),
          t('Jatuh tempo hari ini'),
          body,
          d,
        );
      }
    } catch (e) {
      debugPrint('scheduleReminder gagal: $e');
    }
  }

  static Future<void> cancelReminder(String docId) async {
    if (!ok) return;
    await init();
    for (var k = 0; k < 4; k++) {
      await _p.cancel(id: _rid(docId, k));
    }
  }

  // ---------------- Target tabungan ----------------

  /// Jadwalkan pengingat menabung sesuai frekuensi (harian/mingguan/bulanan).
  /// Periode yang sudah dicatat tabungannya dilewati.
  static Future<void> scheduleTarget(
    String docId,
    Map<String, dynamic> m,
  ) async {
    if (!ok) return;
    await init();
    try {
      await cancelTarget(docId);
      if (prefs['target'] == false || m['done'] == true) return;
      final freq = (m['freq'] ?? 'daily') as String;
      final name = (m['name'] ?? '') as String;
      final per = (m['perPeriod'] ?? 0) as num;
      final h = (m['remindHour'] ?? 19) as int;
      final mi = (m['remindMinute'] ?? 0) as int;
      final deadline = (m['deadline'] as Timestamp).toDate();
      final start = (m['startDate'] as Timestamp?)?.toDate() ?? DateTime.now();
      final last = (m['lastDepositAt'] as Timestamp?)?.toDate();
      final saved = savedThisPeriod(freq, last);
      final now = DateTime.now();
      final end = DateTime(deadline.year, deadline.month, deadline.day, 23, 59);
      final d = _d('target', t('Target Tabungan'));
      final unit = freq == 'weekly'
          ? t('minggu')
          : (freq == 'monthly' ? t('bulan') : t('hari'));
      final body = t('Catat tabungan untuk "{n}": sekitar {x} per {u}', {
        'n': name,
        'x': rp(per),
        'u': unit,
      });
      final max = freq == 'daily' ? 14 : (freq == 'weekly' ? 8 : 6);
      var idx = 0;
      for (var k = 0; k < max + 2 && idx < max; k++) {
        DateTime when;
        if (freq == 'weekly') {
          var w = DateTime(now.year, now.month, now.day, h, mi);
          while (w.weekday != start.weekday) {
            w = w.add(const Duration(days: 1));
          }
          when = w.add(Duration(days: 7 * k));
        } else if (freq == 'monthly') {
          final dom = start.day > 28 ? 28 : start.day;
          when = DateTime(now.year, now.month + k, dom, h, mi);
        } else {
          when = DateTime(now.year, now.month, now.day + k, h, mi);
        }
        if (when.isAfter(end)) break;
        if (!when.isAfter(now)) continue;
        if (saved && periodStart(freq, when) == periodStart(freq, now))
          continue;
        await _at(_tid(docId, idx++), when, t('Waktunya menabung 💰'), body, d);
      }
      final dl = DateTime(deadline.year, deadline.month, deadline.day, 9, 0);
      await _at(
        _tid(docId, 39),
        dl,
        t('Batas waktu target hari ini'),
        t('{n}: terkumpul {a} dari {g}', {
          'n': name,
          'a': rp((m['saved'] ?? 0) as num),
          'g': rp((m['goal'] ?? 0) as num),
        }),
        d,
      );
    } catch (e) {
      debugPrint('scheduleTarget gagal: $e');
    }
  }

  static Future<void> cancelTarget(String docId) async {
    if (!ok) return;
    await init();
    for (var k = 0; k < 40; k++) {
      await _p.cancel(id: _tid(docId, k));
    }
  }

  static Future<void> targetReached(String name, num goal) async {
    if (!ok) return;
    await init();
    try {
      await _p.show(
        id: _tid(name, 38),
        title: t('🎉 Selamat!'),
        body: t('Tabungan Anda untuk "{n}" sudah mencapai target {g}', {
          'n': name,
          'g': rp(goal),
        }),
        notificationDetails: _d('target', t('Target Tabungan')),
      );
    } catch (_) {}
  }

  /// Jika jam pengingat hari ini sudah lewat dan tabungan periode ini belum dicatat,
  /// tampilkan satu pemberitahuan per periode.
  static Future<void> _nudge(String docId, Map<String, dynamic> m) async {
    try {
      if (prefs['target'] == false || m['done'] == true) return;
      final freq = (m['freq'] ?? 'daily') as String;
      final last = (m['lastDepositAt'] as Timestamp?)?.toDate();
      if (savedThisPeriod(freq, last)) return;
      final now = DateTime.now();
      final h = (m['remindHour'] ?? 19) as int;
      final mi = (m['remindMinute'] ?? 0) as int;
      if (now.isBefore(DateTime(now.year, now.month, now.day, h, mi))) return;
      final key =
          'nudge_${docId}_${periodStart(freq, now).millisecondsSinceEpoch}';
      final sp = await SharedPreferences.getInstance();
      if (sp.getBool(key) == true) return;
      await sp.setBool(key, true);
      final name = (m['name'] ?? '') as String;
      final unit = freq == 'weekly'
          ? t('minggu ini')
          : (freq == 'monthly' ? t('bulan ini') : t('hari ini'));
      await _p.show(
        id: _tid(docId, 37),
        title: t('Tabungan belum dicatat'),
        body: t('Anda belum mencatat tabungan untuk "{n}" {u}. Yuk menabung!', {
          'n': name,
          'u': unit,
        }),
        notificationDetails: _d('target', t('Target Tabungan')),
      );
    } catch (_) {}
  }

  // ---------------- Pengingat catat transaksi harian ----------------

  static const _dailyBase = 1800000000; // ID tetap: _dailyBase + 0..13
  static const _lowId = 1800000100;

  /// Batas saldo menipis (Rp).
  static const lowBalanceLimit = 50000;

  /// Jadwalkan pengingat 14 hari ke depan pukul 20.00. Pengingat hari ini
  /// dilewati bila sudah ada transaksi yang tercatat hari ini.
  static Future<void> scheduleDaily() async {
    if (!ok) return;
    await init();
    try {
      for (var k = 0; k < 14; k++) {
        await _p.cancel(id: _dailyBase + k);
      }
      if (prefs['daily'] == false) return;
      final now = DateTime.now();
      var doneToday = false;
      try {
        final start = DateTime(now.year, now.month, now.day);
        final r = await Db.col('transactions')
            .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
            .limit(1)
            .get();
        doneToday = r.docs.isNotEmpty;
      } catch (_) {}
      final d = _d('catat', t('Pengingat Catat Transaksi'));
      for (var k = 0; k < 14; k++) {
        if (k == 0 && doneToday) continue;
        final when = DateTime(now.year, now.month, now.day + k, 20, 0);
        await _at(
          _dailyBase + k,
          when,
          t('Sudah catat transaksi hari ini? 📝'),
          t(
            'Catat pemasukan dan pengeluaranmu supaya keuanganmu tetap terpantau.',
          ),
          d,
        );
      }
    } catch (e) {
      debugPrint('scheduleDaily gagal: $e');
    }
  }

  /// Dipanggil setelah transaksi tersimpan: perbarui pengingat harian dan
  /// cek apakah saldo baru saja turun di bawah batas.
  static void afterTransaction(num before, num after) {
    scheduleDaily();
    checkLowBalance(before, after);
  }

  /// Peringatan hanya muncul saat saldo MELEWATI batas ke bawah (tidak berulang).
  static Future<void> checkLowBalance(num before, num after) async {
    if (!ok || prefs['low'] == false) return;
    if (before < lowBalanceLimit || after >= lowBalanceLimit) return;
    await init();
    try {
      await _p.show(
        id: _lowId,
        title: t('Saldo menipis ⚠️'),
        body: t('Sisa saldo kamu {x}. Yuk atur pengeluaran.', {'x': rp(after)}),
        notificationDetails: _d('saldo', t('Saldo Menipis')),
      );
    } catch (_) {}
  }

  // ---------------- Umum ----------------

  /// Jadwalkan ulang semua pengingat & target aktif (dipanggil saat aplikasi dibuka).
  static Future<void> syncAll() async {
    if (!ok) return;
    await init();
    try {
      final u = await Db.me.get();
      final n = u.data()?['notif'];
      if (n is Map) {
        n.forEach((k, v) {
          if (v is bool) prefs['$k'] = v;
        });
      }
      await scheduleDaily();
      final rs = await Db.col(
        'reminders',
      ).where('done', isEqualTo: false).get();
      for (final d in rs.docs) {
        final m = d.data();
        if (m['notify'] == true) {
          await scheduleReminder(
            d.id,
            (m['name'] ?? '') as String,
            (m['amount'] ?? 0) as num,
            (m['due'] as Timestamp).toDate(),
            hour: (m['hour'] ?? 8) as int,
            minute: (m['minute'] ?? 0) as int,
            immediate: false,
          );
        } else {
          await cancelReminder(d.id);
        }
      }
      final ts = await Db.col('targets').where('done', isEqualTo: false).get();
      for (final d in ts.docs) {
        await scheduleTarget(d.id, d.data());
        await _nudge(d.id, d.data());
      }
    } catch (e) {
      debugPrint('syncAll gagal: $e');
    }
  }

  static Future<void> cancelAll() async {
    if (!ok) return;
    await init();
    try {
      await _p.cancelAll();
    } catch (_) {}
  }

  static Future<void> test() async {
    if (!ok) return;
    await init();
    await _p.show(
      id: 999999,
      title: 'PayTrack',
      body: t('Tes notifikasi berhasil 🎉'),
      notificationDetails: _d('pembayaran', t('Pengingat Pembayaran')),
    );
  }

  /// Menampilkan notifikasi instan langsung di ponsel (mis. untuk verifikasi atau reset password).
  static Future<void> showInstant(
    String title,
    String body, {
    String channel = 'autentikasi',
    String channelName = 'Autentikasi & Akun',
  }) async {
    if (!ok) return;
    await init();
    try {
      await _p.show(
        id: (DateTime.now().millisecondsSinceEpoch & 0x7fffffff),
        title: title,
        body: body,
        notificationDetails: _d(channel, channelName),
      );
    } catch (e) {
      debugPrint('Notif.showInstant gagal: $e');
    }
  }
}
