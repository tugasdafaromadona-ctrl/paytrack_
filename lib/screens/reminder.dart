import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../theme.dart';
import '../data.dart';
import '../l10n.dart';
import '../notif.dart';

// Pengingat Pembayaran
class ReminderScreen extends StatefulWidget {
  const ReminderScreen({super.key});
  @override
  State<ReminderScreen> createState() => _ReminderState();
}

class _ReminderState extends State<ReminderScreen> {
  int tab = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('Pengingat Pembayaran'))),
        floatingActionButton: FloatingActionButton(
            backgroundColor: kBlue,
            foregroundColor: Colors.white,
            onPressed: () => go(context, const AddReminderScreen()),
            child: const Icon(Icons.add)),
        body: qs(Db.col('reminders').orderBy('due'), (all) {
          final docs = all.where((d) {
            final done = d.data()['done'] == true;
            return tab == 0 || (tab == 1 ? !done : done);
          }).toList();
          final today = DateTime.now();
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
            Seg([t('Semua'), t('Aktif'), t('Selesai')], tab, (v) => setState(() => tab = v)),
            const SizedBox(height: 14),
            if (docs.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(t('Belum ada pengingat')))),
            for (final d in docs)
              Builder(builder: (_) {
                final m = d.data();
                final due = (m['due'] as Timestamp).toDate();
                final dd = DateTime(due.year, due.month, due.day).difference(DateTime(today.year, today.month, today.day)).inDays;
                final done = m['done'] == true;
                final hh = (m['hour'] ?? 8) as int, mm = (m['minute'] ?? 0) as int;
                final String txt;
                final Color col;
                if (done) {
                  txt = t('Selesai');
                  col = Colors.grey;
                } else if (dd < 0) {
                  txt = t('Terlambat');
                  col = kRed;
                } else if (dd == 0) {
                  txt = t('Hari ini');
                  col = kRed;
                } else {
                  txt = t('{n} hari lagi', {'n': dd});
                  col = dd <= 3 ? kRed : (dd <= 7 ? kAmber : kGreen);
                }
                return Box(
                  child: Row(children: [
                    CircleAvatar(backgroundColor: kBlue.withAlpha(30), child: const Icon(Icons.receipt_long, color: kBlue)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text((m['name'] ?? '') as String, style: const TextStyle(fontWeight: FontWeight.w700))),
                        chip(txt, col),
                      ]),
                      Text(rp((m['amount'] ?? 0) as num), style: const TextStyle(fontWeight: FontWeight.w600)),
                      Row(children: [
                        Expanded(child: Text('${t('Jatuh tempo')}: ${tgl(due)} • ${jam(hh, mm)}', style: const TextStyle(fontSize: 11))),
                        Icon(m['notify'] == true ? Icons.notifications_active : Icons.notifications_off_outlined,
                            size: 15, color: m['notify'] == true ? kBlue : Colors.grey),
                      ]),
                    ])),
                    PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'del') {
                          await Notif.cancelReminder(d.id);
                          await d.reference.delete();
                        } else {
                          await d.reference.update({'done': !done});
                          if (!done) {
                            await Notif.cancelReminder(d.id);
                          } else if (m['notify'] == true) {
                            await Notif.scheduleReminder(d.id, (m['name'] ?? '') as String, (m['amount'] ?? 0) as num, due,
                                hour: hh, minute: mm, immediate: false);
                          }
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'toggle', child: Text(done ? t('Tandai aktif') : t('Tandai selesai'))),
                        PopupMenuItem(value: 'del', child: Text(t('Hapus'))),
                      ],
                    ),
                  ]),
                );
              }),
          ]);
        }),
      );
}

// Tambah Pengingat
class AddReminderScreen extends StatefulWidget {
  const AddReminderScreen({super.key});
  @override
  State<AddReminderScreen> createState() => _AddRemState();
}

class _AddRemState extends State<AddReminderScreen> {
  final name = TextEditingController(), amount = TextEditingController(), note = TextEditingController();
  DateTime date = DateTime.now().add(const Duration(days: 1));
  TimeOfDay time = const TimeOfDay(hour: 8, minute: 0);
  bool notify = true, busy = false;

  Future<void> save() async {
    if (busy) return;
    final a = parseNum(amount.text);
    if (name.text.trim().isEmpty || a == null || a <= 0) {
      toast(context, t('Nama dan jumlah wajib diisi'));
      return;
    }
    setState(() => busy = true);
    try {
      final day = DateTime(date.year, date.month, date.day);
      final ref = await Db.col('reminders').add({
        'name': name.text.trim(),
        'amount': a,
        'due': Timestamp.fromDate(day),
        'hour': time.hour,
        'minute': time.minute,
        'note': note.text.trim(),
        'notify': notify,
        'done': false,
      });
      if (notify) {
        await Notif.requestPermission();
        await Notif.scheduleReminder(ref.id, name.text.trim(), a, day, hour: time.hour, minute: time.minute);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        toast(context, '${t('Gagal menyimpan')}: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('Tambah Pengingat'))),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          lbl('Nama Pembayaran'),
          AppField(name, 'Contoh: Kos'),
          lbl('Jumlah'),
          AppField(amount, '750000', prefix: 'Rp ', type: TextInputType.number),
          lbl('Tanggal Jatuh Tempo'),
          DateTile(date, (d) => setState(() => date = d), first: DateTime.now()),
          lbl('Jam Pengingat'),
          TimeTile(time, (x) => setState(() => time = x)),
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(t('Notifikasi dikirim sehari sebelumnya dan pada hari jatuh tempo di jam ini.'), style: const TextStyle(fontSize: 11)),
          ),
          lbl('Keterangan'),
          AppField(note, 'Bayar kos bulanan', lines: 2),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Aktifkan Pengingat')),
              value: notify,
              onChanged: (v) => setState(() => notify = v)),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: busy ? null : save, child: Text(t('Simpan'))),
        ]),
      );
}
