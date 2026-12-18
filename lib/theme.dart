import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'l10n.dart';

const kBlue = Color(0xFF1560E8);
const kDark = Color(0xFF0B2A6F);
const kGreen = Color(0xFF16A34A);
const kRed = Color(0xFFE53935);
const kAmber = Color(0xFFFFB400);

final themeMode = ValueNotifier<ThemeMode>(ThemeMode.light);
// Tema hadiah Level 3: diterapkan ke seluruh aplikasi saat hadiah aktif.
final rewardThemeSeed = ValueNotifier<Color>(kBlue);
Color get currentThemeSeed => rewardThemeSeed.value;
void setRewardTheme(int? level) {
  final next = level == 3 ? const Color(0xFF7C3AED) : kBlue;
  if (rewardThemeSeed.value != next) rewardThemeSeed.value = next;
}

/// Gradasi header utama aplikasi: dinamis mengikuti hadiah/tema aktif (mis. Tema Ungu Eksklusif Level 3).
List<Color> get primaryGradient =>
    rewardThemeSeed.value == const Color(0xFF7C3AED)
    ? const [Color(0xFF7C3AED), Color(0xFF4C1D95)]
    : const [kBlue, Color(0xFF0B3FB0)];

String get _loc => isEn ? 'en_US' : 'id_ID';
String rp(num v) => NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
).format(v);
String tgl(DateTime d) => DateFormat('d MMM yyyy', _loc).format(d);
String tglLong(DateTime d) => DateFormat('d MMMM yyyy', _loc).format(d);
String tglJam(DateTime d) => DateFormat('d MMM yyyy, HH:mm', _loc).format(d);
String dayShort(DateTime d) => DateFormat.E(_loc).format(d);
String monthShort(DateTime d) => DateFormat.MMM(_loc).format(d);
String jam(int h, int m) =>
    '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

/// Angka ringkas untuk sumbu grafik: 1,5 jt / 250 rb (ID) atau 1.5M / 250K (EN).
String rpShort(num v) {
  final a = v.abs();
  String f(double x) {
    final s = x == x.roundToDouble()
        ? x.toStringAsFixed(0)
        : x.toStringAsFixed(1);
    return isEn ? s : s.replaceAll('.', ',');
  }

  if (a >= 1e9) return '${f(v / 1e9)} ${isEn ? 'B' : 'M'}';
  if (a >= 1e6) return '${f(v / 1e6)} ${isEn ? 'M' : 'jt'}';
  if (a >= 1e3) return '${f(v / 1e3)} ${isEn ? 'K' : 'rb'}';
  return f(v.toDouble());
}

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color surf(BuildContext c) =>
    isDark(c) ? const Color(0xFF18213A) : Colors.white;
void go(BuildContext c, Widget w) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => w));
void toast(BuildContext c, String m) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
num? parseNum(String s) =>
    num.tryParse(s.replaceAll('.', '').replaceAll(',', '').trim());

/// Memberi titik pemisah ribuan saat mengetik angka: 150000000 -> 150.000.000.
/// Nilainya tetap terbaca benar oleh [parseNum].
class ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue(text: '');
    final d = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final buf = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && (d.length - i) % 3 == 0) buf.write('.');
      buf.write(d[i]);
    }
    final text = buf.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Color(0xFFD6E2FF)),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: currentThemeSeed,
      brightness: b,
    ),
    scaffoldBackgroundColor: dark
        ? const Color(0xFF0E1525)
        : const Color(0xFFF4F7FF),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: dark ? Colors.white : kDark,
      ),
      iconTheme: IconThemeData(color: dark ? Colors.white : kDark),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF18213A) : Colors.white,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: currentThemeSeed, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: currentThemeSeed,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
  );
}

/// Label kecil di atas field (otomatis diterjemahkan).
Widget lbl(String s) => Padding(
  padding: const EdgeInsets.only(top: 14, bottom: 6),
  child: Text(
    t(s),
    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
  ),
);

class Box extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap, onLong;
  final EdgeInsets pad, margin;
  const Box({
    super.key,
    required this.child,
    this.onTap,
    this.onLong,
    this.pad = const EdgeInsets.all(14),
    this.margin = const EdgeInsets.only(bottom: 10),
  });
  @override
  Widget build(BuildContext c) => Padding(
    padding: margin,
    child: Material(
      color: surf(c),
      elevation: 1.5,
      shadowColor: kBlue.withAlpha(60),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        onLongPress: onLong,
        child: Padding(padding: pad, child: child),
      ),
    ),
  );
}

class AppField extends StatefulWidget {
  final TextEditingController c;
  final String hint;
  final IconData? icon;
  final bool pass, enabled, thousands;
  final TextInputType? type;
  final int lines;
  final String? prefix;
  final ValueChanged<String>? onChanged;
  const AppField(
    this.c,
    this.hint, {
    super.key,
    this.icon,
    this.pass = false,
    this.type,
    this.lines = 1,
    this.prefix,
    this.enabled = true,
    this.thousands = false,
    this.onChanged,
  });
  @override
  State<AppField> createState() => _AppFieldState();
}

class _AppFieldState extends State<AppField> {
  bool hide = true;
  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.c,
    obscureText: widget.pass && hide,
    keyboardType: widget.type,
    inputFormatters: widget.thousands ? [ThousandsFormatter()] : null,
    maxLines: widget.pass ? 1 : widget.lines,
    enabled: widget.enabled,
    onChanged: widget.onChanged,
    decoration: InputDecoration(
      hintText: t(widget.hint),
      prefixText: widget.prefix,
      prefixIcon: widget.icon == null ? null : Icon(widget.icon, size: 20),
      suffixIcon: widget.pass
          ? IconButton(
              icon: Icon(
                hide
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20,
              ),
              onPressed: () => setState(() => hide = !hide),
            )
          : null,
    ),
  );
}

/// Pilihan segmen. [items] harus sudah diterjemahkan oleh pemanggil.
class Seg extends StatelessWidget {
  final List<String> items;
  final int sel;
  final ValueChanged<int> onSel;
  final List<Color>? colors;
  const Seg(this.items, this.sel, this.onSel, {super.key, this.colors});
  @override
  Widget build(BuildContext c) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: kBlue.withAlpha(30),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        for (var i = 0; i < items.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => onSel(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sel == i ? (colors?[i] ?? kBlue) : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  items[i],
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: sel == i
                        ? Colors.white
                        : Theme.of(c).colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class DateTile extends StatelessWidget {
  final DateTime date;
  final ValueChanged<DateTime> onPick;
  final DateTime? first, last;
  const DateTile(this.date, this.onPick, {super.key, this.first, this.last});
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () async {
      final d = await showDatePicker(
        context: context,
        initialDate: date,
        firstDate: first ?? DateTime(2020),
        lastDate: last ?? DateTime(2100),
      );
      if (d != null) onPick(d);
    },
    child: InputDecorator(
      decoration: const InputDecoration(
        suffixIcon: Icon(Icons.calendar_today_outlined, size: 20),
      ),
      child: Text(tgl(date)),
    ),
  );
}

class TimeTile extends StatelessWidget {
  final TimeOfDay time;
  final ValueChanged<TimeOfDay> onPick;
  const TimeTile(this.time, this.onPick, {super.key});
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () async {
      final x = await showTimePicker(context: context, initialTime: time);
      if (x != null) onPick(x);
    },
    child: InputDecorator(
      decoration: const InputDecoration(
        suffixIcon: Icon(Icons.access_time, size: 20),
      ),
      child: Text(jam(time.hour, time.minute)),
    ),
  );
}

class Avatar extends StatelessWidget {
  final String? photo;
  final String name;
  final double radius;
  const Avatar({super.key, this.photo, required this.name, this.radius = 24});
  @override
  Widget build(BuildContext context) {
    ImageProvider? img;
    if (photo != null && photo!.isNotEmpty) {
      try {
        img = MemoryImage(base64Decode(photo!));
      } catch (_) {}
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: kBlue,
      backgroundImage: img,
      child: img == null
          ? Text(
              name.isEmpty ? '?' : name[0].toUpperCase(),
              style: TextStyle(
                color: Colors.white,
                fontSize: radius * 0.9,
                fontWeight: FontWeight.w800,
              ),
            )
          : null,
    );
  }
}

Widget chip(String text, Color c) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
  decoration: BoxDecoration(
    color: c.withAlpha(35),
    borderRadius: BorderRadius.circular(8),
  ),
  child: Text(
    text,
    style: TextStyle(fontSize: 10.5, color: c, fontWeight: FontWeight.w700),
  ),
);
