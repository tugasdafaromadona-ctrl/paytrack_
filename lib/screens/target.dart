import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme.dart';
import '../data.dart';
import '../l10n.dart';
import '../notif.dart';

String freqName(String f) => f == 'weekly'
    ? t('Mingguan')
    : (f == 'monthly' ? t('Bulanan') : t('Harian'));
String freqUnit(String f) =>
    f == 'weekly' ? t('minggu') : (f == 'monthly' ? t('bulan') : t('hari'));
IconData freqIcon(String f) => f == 'weekly'
    ? Icons.view_week_outlined
    : (f == 'monthly' ? Icons.calendar_month_outlined : Icons.today_outlined);

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Chip status periode: sudah / belum menabung.
Widget targetStatus(Map<String, dynamic> m) {
  final goal = (m['goal'] ?? 0) as num;
  final saved = (m['saved'] ?? 0) as num;
  if (saved > goal && goal > 0) {
    return chip('Surplus +${rp(saved - goal)} 🎉', const Color(0xFFD97706));
  }
  if (m['done'] == true || (goal > 0 && saved >= goal))
    return chip(t('Tercapai ✓'), kGreen);
  final freq = (m['freq'] ?? 'daily') as String;
  final last = (m['lastDepositAt'] as Timestamp?)?.toDate();
  final ok = savedThisPeriod(freq, last);
  final label = freq == 'weekly'
      ? (ok ? t('Sudah menabung minggu ini ✓') : t('Belum menabung minggu ini'))
      : (freq == 'monthly'
            ? (ok
                  ? t('Sudah menabung bulan ini ✓')
                  : t('Belum menabung bulan ini'))
            : (ok
                  ? t('Sudah menabung hari ini ✓')
                  : t('Belum menabung hari ini')));
  return chip(label, ok ? kGreen : kRed);
}

/// Kotak rencana: harian / mingguan / bulanan.
Widget planBox(Plan p, String sel) {
  Widget row(String f) {
    final on = sel == f;
    return Opacity(
      opacity: on ? 1 : 0.5,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: on ? kBlue.withAlpha(28) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: on ? kBlue : Colors.grey.withAlpha(80)),
        ),
        child: Row(
          children: [
            Icon(freqIcon(f), size: 18, color: kBlue),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t('Per {u}', {'u': freqUnit(f)}),
                style: TextStyle(
                  fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            Text(
              rp(p.per(f)),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(width: 6),
            Text('× ${p.count(f)}', style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }

  return Column(children: [row('daily'), row('weekly'), row('monthly')]);
}

Future<void> showCongrats(BuildContext c, String name, num goal) => showDialog(
  context: c,
  builder: (dctx) => AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('🎉', style: TextStyle(fontSize: 56)),
        const SizedBox(height: 8),
        Text(
          t('Selamat!'),
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          t('Tabungan Anda sudah mencapai target'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Text(
          '$name • ${rp(goal)}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: kBlue, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => Navigator.pop(dctx),
          child: Text(t('Hore!')),
        ),
      ],
    ),
  ),
);

/// Catat tabungan ke target. true bila target tercapai.
Future<bool> addDeposit(
  DocumentReference<Map<String, dynamic>> ref,
  num amount,
  String note,
) async {
  final snap = await ref.get();
  final m = snap.data()!;
  final saved = (m['saved'] ?? 0) as num;
  final goal = (m['goal'] ?? 0) as num;
  if (goal > 0 && saved + amount > goal) {
    throw StateError('Nominal melebihi sisa target tabungan.');
  }
  final reached = saved + amount >= goal;
  final now = Timestamp.now();
  final b = FirebaseFirestore.instance.batch();
  b.set(ref.collection('deposits').doc(), {
    'amount': amount,
    'note': note,
    'date': now,
    'fromBalance': true,
  });
  // Uang yang ditabung keluar dari saldo (gagal bila saldo tidak cukup).
  await Db.addSavingsMove(b, -amount, 'Tabungan: ${m['name'] ?? ''}');
  final upd = <String, dynamic>{
    'saved': FieldValue.increment(amount),
    'lastDepositAt': now,
  };
  if (reached) {
    upd['done'] = true;
    upd['completedAt'] = now;
  }
  b.update(ref, upd);
  await b.commit();
  if (reached) {
    await Notif.cancelTarget(ref.id);
    await Notif.targetReached((m['name'] ?? '') as String, goal);
  } else {
    final fresh = (await ref.get()).data();
    if (fresh != null) await Notif.scheduleTarget(ref.id, fresh);
  }
  return reached;
}

Future<void> deleteDeposit(
  DocumentReference<Map<String, dynamic>> ref,
  QDoc dep,
) async {
  final amt = (dep.data()['amount'] ?? 0) as num;
  final targetSnap = await ref.get();
  final target = targetSnap.data();
  if (!targetSnap.exists || target == null) {
    throw StateError('Target tabungan tidak ditemukan.');
  }

  final savedBefore = (target['saved'] ?? 0) as num;
  final goal = (target['goal'] ?? 0) as num;
  final savedAfter = savedBefore - amt;
  final stillReached = goal > 0 && savedAfter >= goal;

  final b = FirebaseFirestore.instance.batch();
  b.delete(dep.reference);
  if (dep.data()['fromBalance'] == true) {
    await Db.addSavingsMove(
      b,
      amt,
      'Tabungan dibatalkan: ${target['name'] ?? ''}',
    );
  }
  b.update(ref, {
    'saved': FieldValue.increment(-amt),
    'done': stillReached,
    if (!stillReached) 'completedAt': FieldValue.delete(),
  });
  await b.commit();

  final last = await ref
      .collection('deposits')
      .orderBy('date', descending: true)
      .limit(1)
      .get();
  await ref.update({
    'lastDepositAt': last.docs.isEmpty ? null : last.docs.first.data()['date'],
  });
  final fresh = (await ref.get()).data();
  if (fresh != null) {
    if (stillReached) {
      await Notif.cancelTarget(ref.id);
    } else {
      await Notif.scheduleTarget(ref.id, fresh);
    }
  }
}

// Target Tabungan
class TargetScreen extends StatelessWidget {
  const TargetScreen({super.key});

  Widget _card(BuildContext context, QDoc d) {
    final m = d.data();
    final goal = (m['goal'] ?? 0) as num;
    final saved = (m['saved'] ?? 0) as num;
    final done = m['done'] == true;
    final pct = goal > 0 ? (saved / goal).clamp(0.0, 1.0).toDouble() : 0.0;
    final dl = (m['deadline'] as Timestamp).toDate();
    final left = _day(dl).difference(_day(DateTime.now())).inDays;
    final freq = (m['freq'] ?? 'daily') as String;
    final plan = planOf(goal - saved, dl);
    return Box(
      onTap: () => go(context, TargetDetailScreen(id: d.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: (done ? kGreen : kBlue).withAlpha(30),
                child: done
                    ? const Icon(Icons.emoji_events_outlined, color: kGreen)
                    : const Text('🐔', style: TextStyle(fontSize: 22)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (m['name'] ?? '') as String,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      '${rp(saved)} / ${rp(goal)}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Text(
                '${(pct * 100).round()}%',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: pct,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
            color: done ? kGreen : kBlue,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Flexible(child: targetStatus(m)),
              const Spacer(),
              if (!done)
                Text(
                  left < 0
                      ? t('Melewati batas waktu')
                      : t('{n} hari lagi', {'n': left}),
                  style: TextStyle(fontSize: 11, color: left < 0 ? kRed : null),
                ),
            ],
          ),
          if (!done)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                t('Rekomendasi: {x} per {u}', {
                  'x': rp(plan.per(freq)),
                  'u': freqUnit(freq),
                }),
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Target Tabungan'))),
    body: qs(Db.col('targets').orderBy('deadline'), (docs) {
      final active = docs.where((d) => d.data()['done'] != true).toList();
      final done = docs.where((d) => d.data()['done'] == true).toList();
      num total = 0;
      for (final d in active) {
        total += (d.data()['saved'] ?? 0) as num;
      }
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [kBlue, Color(0xFF0B3FB0)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('Total Tabungan Target Aktif'),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  rp(total),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  t('{a} target aktif • {b} tercapai', {
                    'a': active.length,
                    'b': done.length,
                  }),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ],
            ),
          ),
          if (docs.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  t('Belum ada target tabungan'),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          for (final d in active) _card(context, d),
          if (done.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 8),
              child: Text(
                t('Target Tercapai'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          for (final d in done) _card(context, d),
          const SizedBox(height: 6),
          ElevatedButton.icon(
            onPressed: () => go(context, const AddTargetScreen()),
            icon: const Icon(Icons.add),
            label: Text(t('Tambah Target')),
          ),
        ],
      );
    }),
  );
}

// Tambah Target
class AddTargetScreen extends StatefulWidget {
  const AddTargetScreen({super.key});
  @override
  State<AddTargetScreen> createState() => _AddTargetState();
}

class _AddTargetState extends State<AddTargetScreen> {
  final name = TextEditingController(),
      goal = TextEditingController(),
      saved = TextEditingController(),
      note = TextEditingController();
  DateTime date = DateTime.now().add(const Duration(days: 90));
  String freq = 'monthly';
  TimeOfDay time = const TimeOfDay(hour: 19, minute: 0);
  bool busy = false;

  Future<void> save() async {
    if (busy) return;
    final g = parseNum(goal.text);
    final s = parseNum(saved.text) ?? 0;
    if (name.text.trim().isEmpty || g == null || g <= 0) {
      toast(context, t('Nama dan jumlah target wajib diisi'));
      return;
    }
    if (s >= g) {
      toast(
        context,
        t('Jumlah yang sudah terkumpul harus lebih kecil dari target'),
      );
      return;
    }
    setState(() => busy = true);
    try {
      final plan = planOf(g - s, date);
      final ref = Db.col('targets').doc();
      final data = <String, dynamic>{
        'name': name.text.trim(),
        'goal': g,
        'saved': s,
        'startDate': Timestamp.now(),
        'deadline': Timestamp.fromDate(date),
        'freq': freq,
        'perPeriod': plan.per(freq),
        'remindHour': time.hour,
        'remindMinute': time.minute,
        'note': note.text.trim(),
        'done': false,
        'lastDepositAt': null,
      };
      final b = FirebaseFirestore.instance.batch();
      b.set(ref, data);
      if (s > 0) {
        b.set(ref.collection('deposits').doc(), {
          'amount': s,
          'note': t('Saldo awal'),
          'date': Timestamp.now(),
          'fromBalance': true,
        });
        // Uang awal di target keluar dari saldo (gagal bila saldo tidak cukup).
        await Db.addSavingsMove(b, -s, 'Tabungan: ${name.text.trim()}');
      }
      await b.commit();
      await Notif.scheduleTarget(ref.id, data);
      if (mounted) Navigator.pop(context);
    } on InsufficientBalanceException catch (e) {
      if (mounted) {
        setState(() => busy = false);
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Saldo Tidak Cukup'),
            content: Text(
              'Saldo kamu saat ini ${rp(e.balance)}, sedangkan "Setoran Awal" sebesar ${rp(e.needed)}.\n\n'
              'Kecilkan jumlahnya atau tambah pemasukan terlebih dahulu.',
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
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, '${t('Gagal menyimpan')}: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = parseNum(goal.text) ?? 0;
    final s = parseNum(saved.text) ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(t('Tambah Target'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          lbl('Nama Target'),
          AppField(name, 'Contoh: Beli Laptop'),
          lbl('Nominal Target'),
          AppField(
            goal,
            '150.000.000',
            prefix: 'Rp ',
            thousands: true,
            type: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
          lbl('Setoran Awal (opsional)'),
          AppField(
            saved,
            '0',
            prefix: 'Rp ',
            thousands: true,
            type: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 6),
          Text(
            s > 0
                ? t('Saldo kamu akan berkurang {x}.', {'x': rp(s)})
                : t('Uang yang diisi di sini diambil dari saldo kamu.'),
            style: const TextStyle(fontSize: 11.5),
          ),
          lbl('Batas Waktu'),
          DateTile(
            date,
            (d) => setState(() => date = d),
            first: DateTime.now().add(const Duration(days: 1)),
          ),
          lbl('Frekuensi Menabung'),
          Seg(
            [t('Harian'), t('Mingguan'), t('Bulanan')],
            ['daily', 'weekly', 'monthly'].indexOf(freq),
            (i) => setState(() => freq = ['daily', 'weekly', 'monthly'][i]),
          ),
          const SizedBox(height: 6),
          Text(
            t('Pilih frekuensi di atas untuk mengubah rencana.'),
            style: const TextStyle(fontSize: 11.5),
          ),
          const SizedBox(height: 14),
          Text(
            t('Rencana Menabung'),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 8),
          if (g <= 0)
            Box(
              child: Text(
                t(
                  'Isi jumlah target untuk melihat rencana menabung per hari, minggu, dan bulan.',
                ),
                style: const TextStyle(fontSize: 12),
              ),
            )
          else
            Box(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  planBox(planOf(g - s, date), freq),
                  const SizedBox(height: 4),
                  Text(
                    t(
                      'Menabung {x} per {u} selama {n} {u}, target {g} tercapai pada {d}.',
                      {
                        'x': rp(planOf(g - s, date).per(freq)),
                        'u': freqUnit(freq),
                        'n': planOf(g - s, date).count(freq),
                        'g': rp(g),
                        'd': tgl(date),
                      },
                    ),
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ],
              ),
            ),
          lbl('Jam pengingat menabung'),
          TimeTile(time, (x) => setState(() => time = x)),
          lbl('Catatan (opsional)'),
          AppField(note, 'Contoh: Untuk kebutuhan kuliah', lines: 2),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: busy ? null : save,
            child: Text(t('Simpan')),
          ),
        ],
      ),
    );
  }
}

// Catat tabungan
class DepositSheet extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> ref;
  final Map<String, dynamic> data;
  const DepositSheet({super.key, required this.ref, required this.data});
  @override
  State<DepositSheet> createState() => _DepositState();
}

class _DepositState extends State<DepositSheet> {
  late final TextEditingController amount;
  final note = TextEditingController();
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final m = widget.data;
    final freq = (m['freq'] ?? 'daily') as String;
    final plan = planOf(
      ((m['goal'] ?? 0) as num) - ((m['saved'] ?? 0) as num),
      (m['deadline'] as Timestamp).toDate(),
    );
    amount = TextEditingController(
      text: plan.per(freq) > 0
          ? ThousandsFormatter()
                .formatEditUpdate(
                  TextEditingValue.empty,
                  TextEditingValue(text: '${plan.per(freq)}'),
                )
                .text
          : '',
    );
  }

  Future<void> save() async {
    final v = parseNum(amount.text);
    if (v == null || v <= 0) return toast(context, t('Isi nominal yang valid'));

    final goal = (widget.data['goal'] ?? 0) as num;
    final saved = (widget.data['saved'] ?? 0) as num;
    final remaining = goal - saved;

    // Nominal melebihi sisa target -> ditolak, tabungan tidak disimpan.
    if (remaining > 0 && v > remaining) {
      final excess = v - remaining;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          icon: const Icon(Icons.error_outline, color: kRed, size: 40),
          title: const Text('Nominal Melebihi Target'),
          content: Text(
            'Sisa target saat ini adalah ${rp(remaining)}.\n\n'
            'Nominal yang Anda masukkan (${rp(v)}) melebihi target sebesar +${rp(excess)}.\n\n'
            'Tabungan tidak dapat disimpan. Silakan masukkan nominal maksimal ${rp(remaining)}.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
      return;
    }

    if (busy) return;
    setState(() => busy = true);
    final nav = Navigator.of(context);
    try {
      final reached = await addDeposit(widget.ref, v, note.text.trim());
      nav.pop();
      if (reached) {
        await showCongrats(
          nav.context,
          (widget.data['name'] ?? '') as String,
          (widget.data['goal'] ?? 0) as num,
        );
      } else {
        ScaffoldMessenger.of(nav.context).showSnackBar(
          SnackBar(content: Text(t('Tabungan dicatat: {x}', {'x': rp(v)}))),
        );
      }
    } on InsufficientBalanceException catch (e) {
      if (mounted) {
        setState(() => busy = false);
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Saldo Tidak Cukup'),
            content: Text(
              'Saldo kamu saat ini ${rp(e.balance)}, sedangkan tabungan ini sebesar ${rp(e.needed)}.\n\n'
              'Kecilkan nominal atau tambah pemasukan terlebih dahulu.',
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
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, '${t('Gagal menyimpan')}: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final goal = (widget.data['goal'] ?? 0) as num;
    final saved = (widget.data['saved'] ?? 0) as num;
    final remaining = goal - saved;
    final cur = parseNum(amount.text) ?? 0;
    final over = remaining > 0 && cur > remaining;
    return Padding(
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
            t('Catat Tabungan: {n}', {
              'n': (widget.data['name'] ?? '') as String,
            }),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          lbl('Nominal'),
          AppField(
            amount,
            '50.000',
            prefix: 'Rp ',
            thousands: true,
            type: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
          if (over)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Maksimal ${rp(remaining)} (sisa target)',
                style: const TextStyle(
                  color: kRed,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          lbl('Catatan (opsional)'),
          AppField(note, 'Contoh: Sisihkan uang jajan'),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: busy ? null : save,
            child: Text(t('Simpan Tabungan')),
          ),
        ],
      ),
    );
  }
}

// Detail Target
class TargetDetailScreen extends StatelessWidget {
  final String id;
  const TargetDetailScreen({super.key, required this.id});

  Widget _info(IconData i, String l, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Icon(i, size: 19, color: kBlue),
        const SizedBox(width: 10),
        Expanded(child: Text(l, style: const TextStyle(fontSize: 12))),
        Text(
          v,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ],
    ),
  );

  Future<void> _deleteTarget(
    BuildContext context,
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    final depsAll = await ref.collection('deposits').get();
    final tData = (await ref.get()).data();
    final tName = ((tData?['name'] ?? '') as String);
    // Target yang sudah tercapai berarti uangnya terpakai untuk tujuannya,
    // jadi tidak dikembalikan ke saldo. Hanya target yang belum tercapai.
    final isDone = tData?['done'] == true;
    num refund = 0;
    if (!isDone) {
      for (final d in depsAll.docs) {
        if (d.data()['fromBalance'] == true) {
          refund += (d.data()['amount'] ?? 0) as num;
        }
      }
    }
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(t('Hapus target ini?')),
        content: Text(
          refund > 0
              ? '${t('Riwayat tabungan target ini juga akan dihapus.')}\n\n'
                    '${t('Tabungan {x} akan dikembalikan ke saldo kamu.', {'x': rp(refund)})}'
              : t('Riwayat tabungan target ini juga akan dihapus.'),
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
    if (ok != true) return;
    final b = FirebaseFirestore.instance.batch();
    for (final d in depsAll.docs) {
      b.delete(d.reference);
    }
    if (refund > 0) {
      await Db.addSavingsMove(b, refund, 'Target dihapus: $tName');
    }
    b.delete(ref);
    await b.commit();
    await Notif.cancelTarget(ref.id);
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final ref = Db.col('targets').doc(id);
    return Scaffold(
      appBar: AppBar(title: Text(t('Detail Target'))),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: ref.snapshots(),
        builder: (c, s) {
          if (!s.hasData) return loader();
          final m = s.data!.data();
          if (m == null)
            return Center(child: Text(t('Target tidak ditemukan')));
          final goal = (m['goal'] ?? 0) as num;
          final saved = (m['saved'] ?? 0) as num;
          final done = m['done'] == true;
          final pct = goal > 0
              ? (saved / goal).clamp(0.0, 1.0).toDouble()
              : 0.0;
          final dl = (m['deadline'] as Timestamp).toDate();
          final left = _day(dl).difference(_day(DateTime.now())).inDays;
          final freq = (m['freq'] ?? 'daily') as String;
          final plan = planOf(goal - saved, dl);
          final rh = (m['remindHour'] ?? 19) as int,
              rm = (m['remindMinute'] ?? 0) as int;
          final note = (m['note'] ?? '') as String;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: done
                        ? [kGreen, const Color(0xFF0E7A37)]
                        : [kBlue, const Color(0xFF0B3FB0)],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (m['name'] ?? '') as String,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      rp(goal),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: pct,
                      minHeight: 10,
                      backgroundColor: Colors.white24,
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${t('Terkumpul')}\n${rp(saved)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          '${(pct * 100).round()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 20,
                          ),
                        ),
                        Text(
                          saved > goal
                              ? '${t('Kelebihan')}\n+${rp(saved - goal)}'
                              : '${t('Sisa')}\n${rp(goal - saved > 0 ? goal - saved : 0)}',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: saved > goal
                                ? const Color(0xFFFFD166)
                                : Colors.white,
                            fontWeight: saved > goal
                                ? FontWeight.w800
                                : FontWeight.normal,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (saved > goal)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: Row(
                    children: [
                      const Text('🌟', style: TextStyle(fontSize: 26)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t('Target Terlampaui! (Kelebihan Tabungan)'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF92400E),
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t(
                                'Tabungan Anda melebihi target awal sebesar +{s}. Kelebihan tabungan ini tetap aman tercatat dalam aset Anda.',
                                {'s': rp(saved - goal)},
                              ),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF78350F),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else if (done)
                Box(
                  child: Row(
                    children: [
                      const Text('🎉', style: TextStyle(fontSize: 28)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          t('Selamat! Tabungan Anda sudah mencapai target'),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
              Box(
                child: Column(
                  children: [
                    _info(Icons.event_outlined, t('Batas waktu'), tglLong(dl)),
                    _info(
                      Icons.timelapse,
                      t('Sisa waktu'),
                      left < 0
                          ? t('Melewati batas waktu')
                          : t('{n} hari lagi', {'n': left}),
                    ),
                    _info(freqIcon(freq), t('Menabung'), freqName(freq)),
                    _info(Icons.alarm, t('Jam pengingat'), jam(rh, rm)),
                    if (note.isNotEmpty) _info(Icons.notes, t('Catatan'), note),
                  ],
                ),
              ),
              if (!done) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 8),
                  child: Text(
                    t('Rencana Menabung'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                Box(child: planBox(plan, freq)),
                Row(children: [Flexible(child: targetStatus(m))]),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => DepositSheet(ref: ref, data: m),
                  ),
                  icon: const Icon(Icons.add),
                  label: Text(t('Catat Tabungan')),
                ),
              ],
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 8),
                child: Text(
                  t('Riwayat Tabungan'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              qs(ref.collection('deposits').orderBy('date', descending: true), (
                docs,
              ) {
                if (docs.isEmpty)
                  return Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(t('Belum ada tabungan dicatat')),
                  );
                return Column(
                  children: [
                    for (final d in docs)
                      Box(
                        pad: const EdgeInsets.fromLTRB(14, 8, 6, 8),
                        child: Row(
                          children: [
                            const CircleAvatar(
                              radius: 16,
                              backgroundColor: Color(0x2616A34A),
                              child: Icon(Icons.add, size: 18, color: kGreen),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '+ ${rp((d.data()['amount'] ?? 0) as num)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: kGreen,
                                    ),
                                  ),
                                  Text(
                                    (d.data()['note'] ?? '').toString().isEmpty
                                        ? tglJam(
                                            (d.data()['date'] as Timestamp)
                                                .toDate(),
                                          )
                                        : '${d.data()['note']} • ${tglJam((d.data()['date'] as Timestamp).toDate())}',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 20),
                              onPressed: () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (dctx) => AlertDialog(
                                    title: Text(
                                      t('Hapus catatan tabungan ini?'),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dctx, false),
                                        child: Text(t('Batal')),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dctx, true),
                                        child: Text(t('Hapus')),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) await deleteDeposit(ref, d);
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              }),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: kRed,
                  side: const BorderSide(color: kRed),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _deleteTarget(context, ref),
                icon: const Icon(Icons.delete_outline),
                label: Text(t('Hapus Target')),
              ),
            ],
          );
        },
      ),
    );
  }
}
