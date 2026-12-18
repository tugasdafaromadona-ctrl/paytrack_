import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'notif.dart';
import 'theme.dart';

final tabNotifier = ValueNotifier<int>(0);

typedef QDoc = QueryDocumentSnapshot<Map<String, dynamic>>;

/// Dilempar saat suatu perubahan membuat saldo menjadi kurang dari 0.
class InsufficientBalanceException implements Exception {
  /// Saldo akun saat ini.
  final num balance;

  /// Besar saldo yang akan berkurang oleh transaksi ini.
  final num needed;
  const InsufficientBalanceException(this.balance, this.needed);

  num get shortage => needed - balance;

  @override
  String toString() => 'Saldo tidak cukup';
}

class Db {
  static User get user => FirebaseAuth.instance.currentUser!;
  static DocumentReference<Map<String, dynamic>> get me =>
      FirebaseFirestore.instance.collection('users').doc(user.uid);
  static CollectionReference<Map<String, dynamic>> col(String n) =>
      me.collection(n);
  static Stream<List<Tx>> txs() => col('transactions')
      .orderBy('date', descending: true)
      .snapshots()
      .map((s) => s.docs.map(Tx.from).toList());

  /// Pastikan dokumen profil ada dan emailnya selalu sama dengan akun Auth.
  static Future<void> ensureProfile() async {
    try {
      final d = await me.get();
      if (!d.exists) {
        await me.set({
          'name': user.displayName ?? '',
          'email': user.email,
          'phone': '',
          'balance': 0,
          'createdAt': FieldValue.serverTimestamp(),
        });
      } else if (d.data()?['email'] != user.email) {
        await me.set({'email': user.email}, SetOptions(merge: true));
      }
    } catch (_) {}
  }

  /// Ambil saldo akun saat ini langsung dari Firestore (dijamin tidak pernah minus).
  static Future<num> getBalance() async {
    final d = await me.get();
    final bal = (d.data()?['balance'] ?? 0) as num;
    return math.max(0, bal);
  }

  /// Ubah saldo dan sinkronkan dengan catatan transaksi.
  /// Melempar [InsufficientBalanceException] bila saldo tidak mencukupi.
  static Future<void> changeBalance(num delta, String note) async {
    final currentBal = await getBalance();
    if (delta < 0 && currentBal + delta < 0) {
      throw InsufficientBalanceException(currentBal, -delta);
    }
    final newBal = math.max(0, currentBal + delta);
    final b = FirebaseFirestore.instance.batch();
    b.set(me, {'balance': newBal}, SetOptions(merge: true));
    b.set(col('balance_logs').doc(), {
      'amount': delta,
      'note': note,
      'date': Timestamp.now(),
    });
    // Catat juga sebagai dokumen transaksi agar Total Pemasukan / Pengeluaran dan Grafik otomatis sinkron
    final isIncome = delta >= 0;
    b.set(col('transactions').doc(), {
      'type': isIncome ? 'pemasukan' : 'pengeluaran',
      'amount': delta.abs(),
      'category': isIncome ? 'Uang Saku' : 'Lainnya',
      'note': note,
      'date': Timestamp.now(),
    });
    await b.commit();
    Notif.afterTransaction(currentBal, newBal);
  }

  /// Pindahkan uang antara saldo dan tabungan target, ikut dalam batch [b].
  /// [delta] < 0: menabung (saldo berkurang). [delta] > 0: dikembalikan ke saldo.
  /// Hanya dicatat di Riwayat Saldo, bukan sebagai Pemasukan/Pengeluaran.
  /// Melempar [InsufficientBalanceException] bila saldo tidak mencukupi.
  static Future<void> addSavingsMove(
    WriteBatch b,
    num delta,
    String note,
  ) async {
    if (delta == 0) return;
    final currentBal = await getBalance();
    if (delta < 0 && currentBal + delta < 0) {
      throw InsufficientBalanceException(currentBal, -delta);
    }
    b.set(me, {
      'balance': math.max(0, currentBal + delta),
    }, SetOptions(merge: true));
    b.set(col('balance_logs').doc(), {
      'amount': delta,
      'note': note,
      'date': Timestamp.now(),
    });
  }

  /// Tambah transaksi baru dan otomatis perbarui saldo (Pemasukan: +, Pengeluaran: -).
  /// Melempar [InsufficientBalanceException] bila pengeluaran melebihi saldo.
  static Future<void> addTransaction(Map<String, dynamic> data) async {
    final isIncome = data['type'] == 'pemasukan';
    final num amt = data['amount'] ?? 0;
    final delta = isIncome ? amt : -amt;
    final currentBal = await getBalance();
    if (delta < 0 && currentBal + delta < 0) {
      throw InsufficientBalanceException(currentBal, -delta);
    }
    final newBal = math.max(0, currentBal + delta);

    final b = FirebaseFirestore.instance.batch();
    final docRef = col('transactions').doc();
    b.set(docRef, data);
    b.set(me, {'balance': newBal}, SetOptions(merge: true));
    b.set(col('balance_logs').doc(), {
      'amount': delta,
      'note': data['note']?.toString().isNotEmpty == true
          ? '${data['note']} (${data['category']})'
          : '${isIncome ? 'Pemasukan' : 'Pengeluaran'}: ${data['category']}',
      'date': data['date'] ?? Timestamp.now(),
    });
    await b.commit();
    Notif.afterTransaction(currentBal, newBal);
  }

  /// Perbarui transaksi dan sesuaikan saldo berdasarkan selisih nominal/tipe.
  /// Melempar [InsufficientBalanceException] bila hasilnya membuat saldo minus.
  static Future<void> updateTransaction(
    String id,
    Map<String, dynamic> newData,
    Tx oldTx,
  ) async {
    final oldDelta = oldTx.isIn ? oldTx.amount : -oldTx.amount;
    final newIsIncome = newData['type'] == 'pemasukan';
    final num newAmt = newData['amount'] ?? 0;
    final newDelta = newIsIncome ? newAmt : -newAmt;
    final balanceAdjustment = newDelta - oldDelta;
    num? newBal;
    if (balanceAdjustment != 0) {
      final currentBal = await getBalance();
      if (balanceAdjustment < 0 && currentBal + balanceAdjustment < 0) {
        throw InsufficientBalanceException(currentBal, -balanceAdjustment);
      }
      newBal = math.max(0, currentBal + balanceAdjustment);
    }
    final b = FirebaseFirestore.instance.batch();
    b.update(col('transactions').doc(id), newData);
    if (newBal != null) {
      b.set(me, {'balance': newBal}, SetOptions(merge: true));
      b.set(col('balance_logs').doc(), {
        'amount': balanceAdjustment,
        'note': 'Koreksi Transaksi: ${newData['category']}',
        'date': Timestamp.now(),
      });
    }
    await b.commit();
  }

  /// Hapus transaksi dan kembalikan efek saldo (Pengeluaran dihapus: saldo bertambah kembali)
  static Future<void> deleteTransaction(Tx tx) async {
    final b = FirebaseFirestore.instance.batch();
    b.delete(col('transactions').doc(tx.id));
    final reverseDelta = tx.isIn ? -tx.amount : tx.amount;
    final currentBal = await getBalance();
    final newBal = math.max(0, currentBal + reverseDelta);
    b.set(me, {'balance': newBal}, SetOptions(merge: true));
    b.set(col('balance_logs').doc(), {
      'amount': reverseDelta,
      'note': 'Hapus: ${tx.cat}',
      'date': Timestamp.now(),
    });
    await b.commit();
  }

  /// Sinkronkan saldo akun langsung dari akumulasi seluruh transaksi (tidak pernah negatif)
  static Future<num> syncBalanceWithTransactions() async {
    final s = await col('transactions').get();
    num total = 0;
    for (final doc in s.docs) {
      final m = doc.data();
      final isInc = m['type'] == 'pemasukan';
      final num a = m['amount'] ?? 0;
      total += isInc ? a : -a;
    }
    // Uang yang dipindahkan ke tabungan target tidak lagi ada di saldo.
    final tgs = await col('targets').get();
    for (final tg in tgs.docs) {
      final deps = await tg.reference.collection('deposits').get();
      for (final dep in deps.docs) {
        if (dep.data()['fromBalance'] == true) {
          total -= (dep.data()['amount'] ?? 0) as num;
        }
      }
    }
    total = math.max(0, total);
    await me.set({'balance': total}, SetOptions(merge: true));
    await col('balance_logs').add({
      'amount': total,
      'note': 'Sinkronisasi total riwayat transaksi',
      'date': Timestamp.now(),
    });
    return total;
  }

  static Future<void> claimMission(String missionKey, int xp) async {
    await me.set({
      'claimedMissions': FieldValue.arrayUnion([missionKey]),
      'bonusXp': FieldValue.increment(xp),
    }, SetOptions(merge: true));
  }

  static Future<void> _deleteCol(
    CollectionReference<Map<String, dynamic>> c,
  ) async {
    while (true) {
      final s = await c.limit(300).get();
      if (s.docs.isEmpty) break;
      final b = FirebaseFirestore.instance.batch();
      for (final d in s.docs) {
        b.delete(d.reference);
      }
      await b.commit();
    }
  }

  static Future<void> deleteAllData() async {
    final targets = await col('targets').get();
    for (final d in targets.docs) {
      await _deleteCol(d.reference.collection('deposits'));
    }
    for (final n in ['transactions', 'targets', 'reminders', 'balance_logs']) {
      await _deleteCol(col(n));
    }
    await me.delete();
  }
}

class Tx {
  final String id, type, cat, note;
  final num amount;
  final DateTime date;
  final String? mood;
  Tx(
    this.id,
    this.type,
    this.cat,
    this.note,
    this.amount,
    this.date, {
    this.mood,
  });
  factory Tx.from(QDoc d) {
    final m = d.data();
    return Tx(
      d.id,
      m['type'] ?? 'pengeluaran',
      m['category'] ?? 'Lainnya',
      m['note'] ?? '',
      m['amount'] ?? 0,
      (m['date'] as Timestamp).toDate(),
      mood: m['mood'] as String?,
    );
  }
  bool get isIn => type == 'pemasukan';
}

const kExp = <String, (IconData, Color)>{
  'Makanan': (Icons.restaurant, Color(0xFFE53935)),
  'Transportasi': (Icons.directions_car, Color(0xFFF59E0B)),
  'Kebutuhan Kuliah': (Icons.school, Color(0xFF1560E8)),
  'Internet': (Icons.wifi, Color(0xFF0EA5E9)),
  'Hiburan': (Icons.sports_esports, Color(0xFF8B5CF6)),
  'Kebutuhan Pribadi': (Icons.person, Color(0xFFB45309)),
  'Lainnya': (Icons.more_horiz, Color(0xFF64748B)),
};
const kInc = <String, (IconData, Color)>{
  'Uang Saku': (Icons.account_balance_wallet, kGreen),
  'Pekerjaan Sampingan': (Icons.work, Color(0xFF0EA5E9)),
  'Freelance': (Icons.laptop_mac, Color(0xFF8B5CF6)),
  'Beasiswa': (Icons.school, kBlue),
  'Lainnya': (Icons.more_horiz, Color(0xFF64748B)),
};
(IconData, Color) catOf(String n, bool income) =>
    (income ? kInc : kExp)[n] ?? (Icons.label, const Color(0xFF64748B));

Widget loader() => const Center(child: CircularProgressIndicator());

Widget withTx(Widget Function(List<Tx>) b) => StreamBuilder<List<Tx>>(
  stream: Db.txs(),
  builder: (c, s) {
    if (s.hasError) return Center(child: Text('Error: ${s.error}'));
    if (!s.hasData) return loader();
    return b(s.data!);
  },
);

Widget qs(Query<Map<String, dynamic>> q, Widget Function(List<QDoc>) b) =>
    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: q.snapshots(),
      builder: (c, s) {
        if (s.hasError) return Center(child: Text('Error: ${s.error}'));
        if (!s.hasData) return loader();
        return b(s.data!.docs);
      },
    );

// ---------- Target tabungan: perhitungan rencana & periode ----------

class Plan {
  final int days, weeks, months, perDay, perWeek, perMonth;
  Plan(
    this.days,
    this.weeks,
    this.months,
    this.perDay,
    this.perWeek,
    this.perMonth,
  );
  int per(String f) =>
      f == 'weekly' ? perWeek : (f == 'monthly' ? perMonth : perDay);
  int count(String f) =>
      f == 'weekly' ? weeks : (f == 'monthly' ? months : days);
}

/// Berapa yang harus ditabung per hari / minggu / bulan agar [remaining] tercapai di [deadline].
Plan planOf(num remaining, DateTime deadline) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final dl = DateTime(deadline.year, deadline.month, deadline.day);
  final days = math.max(1, dl.difference(today).inDays);
  final weeks = math.max(1, (days / 7).ceil());
  var months = (dl.year - today.year) * 12 + dl.month - today.month;
  if (dl.day > today.day) months++;
  months = math.max(1, months);
  final r = remaining > 0 ? remaining : 0;
  int c(int n) => (r / n).ceil();
  return Plan(days, weeks, months, c(days), c(weeks), c(months));
}

DateTime periodStart(String freq, DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  if (freq == 'weekly') return day.subtract(Duration(days: day.weekday - 1));
  if (freq == 'monthly') return DateTime(d.year, d.month, 1);
  return day;
}

bool savedThisPeriod(String freq, DateTime? last) =>
    last != null && !last.isBefore(periodStart(freq, DateTime.now()));

// ---------- Tag & Klasifikasi Transaksi (Pemasukan vs Pengeluaran) ----------
const kIncomeSources = <String, (String, String, Color)>{
  'gaji': ('Gaji & Upah', '💼', Color(0xFF10B981)),
  'saku': ('Uang Saku / Kiriman', '🤲', Color(0xFF06B6D4)),
  'beasiswa': ('Beasiswa', '🎓', Color(0xFF8B5CF6)),
  'bisnis': ('Bisnis & Investasi', '📈', Color(0xFF3B82F6)),
  'bonus': ('Bonus & Hadiah', '🎁', Color(0xFFF59E0B)),
};

const kExpenseUrgency = <String, (String, String, Color)>{
  'pokok': ('Kebutuhan Pokok', '🔴', Color(0xFFEF4444)),
  'kuliah': ('Kebutuhan Kuliah', '🟡', Color(0xFFF59E0B)),
  'nongkrong': ('Gaya Hidup / Santai', '☕', Color(0xFF8B5CF6)),
  'keinginan': ('Keinginan & Belanja', '💸', Color(0xFFEC4899)),
  'darurat': ('Dana Darurat', '⚠️', Color(0xFFDC2626)),
};

// Kompatibilitas dengan data versi terdahulu
const kMoodsLegacy = <String, (String, String, Color)>{
  'senang': ('Senang', '😊', Color(0xFF10B981)),
  'khilaf': ('Khilaf', '😭', Color(0xFFEF4444)),
  'butuh': ('Kebutuhan', '🛒', Color(0xFF3B82F6)),
  'santai': ('Nongkrong', '☕', Color(0xFFF59E0B)),
  'investasi': ('Investasi', '🚀', Color(0xFF8B5CF6)),
  'stres': ('Stres', '😫', Color(0xFF8B5CF6)),
  'terencana': ('Terencana', '🎯', Color(0xFF0B63F6)),
};

(String, String, Color)? moodOf(String? key) => key == null
    ? null
    : (kIncomeSources[key] ?? kExpenseUrgency[key] ?? kMoodsLegacy[key]);

// ---------- Sistem Daily Streak (Api Konsistensi) ----------
class StreakInfo {
  final int count;
  final bool hasLoggedToday;
  final bool isAtRisk;
  final String message;
  const StreakInfo({
    required this.count,
    required this.hasLoggedToday,
    required this.isAtRisk,
    required this.message,
  });
}

StreakInfo getStreakInfo(List<Tx> txs) {
  if (txs.isEmpty) {
    return const StreakInfo(
      count: 0,
      hasLoggedToday: false,
      isAtRisk: false,
      message: 'Mulai streak pertamamu dengan mencatat hari ini!',
    );
  }

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final yesterday = today.subtract(const Duration(days: 1));

  final dates = <DateTime>{};
  for (final tx in txs) {
    dates.add(DateTime(tx.date.year, tx.date.month, tx.date.day));
  }

  final hasToday = dates.contains(today);
  final hasYesterday = dates.contains(yesterday);

  if (!hasToday && !hasYesterday) {
    return const StreakInfo(
      count: 0,
      hasLoggedToday: false,
      isAtRisk: false,
      message: 'Yuk catat keuangan hari ini untuk menyalakan api streak! 🔥',
    );
  }

  int streak = 0;
  DateTime checkDate = hasToday ? today : yesterday;
  while (dates.contains(checkDate)) {
    streak++;
    checkDate = checkDate.subtract(const Duration(days: 1));
  }

  final isAtRisk = !hasToday && hasYesterday;
  final String msg;
  if (hasToday) {
    if (streak == 1) {
      msg = 'Api streak menyala! Pertahankan besok ya 🔥';
    } else {
      msg = 'Hebat! $streak hari konsisten mencatat keuangan 🔥';
    }
  } else {
    msg = 'Catat hari ini agar rekor $streak harimu tidak padam! ⚠️';
  }

  return StreakInfo(
    count: streak,
    hasLoggedToday: hasToday,
    isAtRisk: isAtRisk,
    message: msg,
  );
}

// ---------- Fun Expense Converter (Kalkulator Seblak / Kopi) ----------
class FunItem {
  final String id, name, unit, emoji;
  final int price;
  const FunItem(this.id, this.name, this.unit, this.emoji, this.price);
}

const kFunItems = [
  FunItem('seblak', 'Seblak Komplit', 'porsi', '🍜', 15000),
  FunItem('kopi', 'Es Kopi Susu', 'cup', '☕', 18000),
  FunItem('boba', 'Boba Brown Sugar', 'gelas', '🧋', 22000),
  FunItem('geprek', 'Ayam Geprek Nasi', 'porsi', '🍗', 14000),
  FunItem('bensin', 'Pertalite', 'liter', '⛽', 10000),
];

(int, String) funEquiv(num amount, FunItem item) {
  if (amount <= 0) return (0, '0 ${item.unit}');
  final count = (amount / item.price).floor();
  return (count, '$count ${item.unit}');
}

// ---------- Financial Health Score (Skor Finansial Mahasiswa) ----------
class FinancialHealth {
  final int score;
  final String status;
  final String emoji;
  final String tip;
  final Color color;
  const FinancialHealth({
    required this.score,
    required this.status,
    required this.emoji,
    required this.tip,
    required this.color,
  });
}

FinancialHealth calculateHealthScore({
  required num income,
  required num expense,
  required num balance,
  int txCount = 999,
}) {
  if (income == 0 && expense == 0) {
    return const FinancialHealth(
      score: 75,
      status: 'Mulai Melangkah',
      emoji: '🌱',
      tip:
          'Catat transaksi pertamamu untuk mulai menganalisis kesehatan keuangan.',
      color: kBlue,
    );
  }

  // Data bulan ini masih sedikit: skor belum bisa dinilai adil.
  if (txCount < 3) {
    return const FinancialHealth(
      score: 75,
      status: 'Mulai Melangkah',
      emoji: '🌱',
      tip:
          'Catat minimal 3 transaksi bulan ini agar skor keuanganmu lebih akurat.',
      color: kBlue,
    );
  }

  final ratio = income > 0 ? (expense / income) : (expense > 0 ? 1.5 : 0.0);
  int score = 80;

  if (ratio <= 0.5) {
    score = 95;
  } else if (ratio <= 0.7) {
    score = 85;
  } else if (ratio <= 0.9) {
    score = 70;
  } else if (ratio <= 1.0) {
    score = 55;
  } else {
    score = 35;
  }

  if (balance < 0) {
    score = (score - 25).clamp(10, 100);
  }

  if (score >= 85) {
    return FinancialHealth(
      score: score,
      status: 'Sultan Bijak',
      emoji: '👑',
      tip:
          'Pengeluaranmu sangat terkontrol! Alokasikan lebih banyak ke target tabungan.',
      color: kGreen,
    );
  } else if (score >= 70) {
    return FinancialHealth(
      score: score,
      status: 'Aman & Terkendali',
      emoji: '🟢',
      tip:
          'Keuangan stabil. Jaga pengeluaran non-primer agar tetap di bawah 30%.',
      color: const Color(0xFF10B981),
    );
  } else if (score >= 50) {
    return FinancialHealth(
      score: score,
      status: 'Waspada Jajan',
      emoji: '🟡',
      tip:
          'Pengeluaran mendekati pemasukan. Kurangi nongkrong atau belanja impulsif.',
      color: kAmber,
    );
  } else {
    return FinancialHealth(
      score: score,
      status: 'Mode Akhir Bulan',
      emoji: '🚨',
      tip: 'Alarm bahaya dompet! Batasi belanja ke kebutuhan pokok saja.',
      color: kRed,
    );
  }
}

// ---------- Level & XP (satu sumber untuk semua layar) ----------
// Batas XP minimum tiap level: Level 1 = 0, Level 2 = 150, dst.
const List<int> kLevelFloors = [0, 150, 400, 850, 1500];

int levelFor(int xp) {
  for (var i = kLevelFloors.length - 1; i > 0; i--) {
    if (xp >= kLevelFloors[i]) return i + 1;
  }
  return 1;
}

int levelFloor(int level) =>
    kLevelFloors[(level.clamp(1, kLevelFloors.length)) - 1];

/// XP yang dibutuhkan untuk naik ke level berikutnya (level maks mengembalikan batasnya sendiri).
int levelNext(int level) =>
    level >= kLevelFloors.length ? kLevelFloors.last : kLevelFloors[level];

String levelName(int level) => switch (level) {
  1 => 'Pemula Keuangan',
  2 => 'Penjaga Keuangan',
  3 => 'Ahli Anggaran',
  4 => 'Master Keuangan',
  _ => 'Legenda PayTrack',
};
