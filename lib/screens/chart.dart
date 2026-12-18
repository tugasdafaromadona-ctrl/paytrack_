import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../theme.dart';
import '../data.dart';
import '../l10n.dart';

const kIncColor = Color(0xFF10B981);
const kOutColor = Color(0xFFF97316);

double _niceStep(double raw) {
  if (raw <= 0) return 1;
  final e = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / e;
  final nf = f <= 1
      ? 1.0
      : (f <= 2 ? 2.0 : (f <= 2.5 ? 2.5 : (f <= 5 ? 5.0 : 10.0)));
  return nf * e;
}

/// (min, max, interval) yang "rapi" untuk sumbu Y.
(double, double, double) niceRange(double minV, double maxV) {
  var lo = math.min(0.0, minV), hi = math.max(0.0, maxV);
  if (hi == lo) hi = lo + 1;
  final step = _niceStep((hi - lo) / 4);
  lo = (lo / step).floor() * step;
  hi = (hi / step).ceil() * step;
  return (lo, hi, step);
}

FlTitlesData _titles(List<String> labels, double step) => FlTitlesData(
  topTitles: const AxisTitles(),
  rightTitles: const AxisTitles(),
  leftTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: 48,
      interval: step,
      getTitlesWidget: (v, meta) => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Text(
          rpShort(v),
          textAlign: TextAlign.right,
          style: const TextStyle(fontSize: 10),
        ),
      ),
    ),
  ),
  bottomTitles: AxisTitles(
    sideTitles: SideTitles(
      showTitles: true,
      reservedSize: 24,
      interval: 1,
      getTitlesWidget: (v, meta) {
        final i = v.toInt();
        if (i < 0 || i >= labels.length || v != i.toDouble()) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            labels[i],
            style: TextStyle(fontSize: labels.length > 8 ? 9 : 10),
          ),
        );
      },
    ),
  ),
);

FlGridData _grid(double step) => FlGridData(
  show: true,
  drawVerticalLine: false,
  horizontalInterval: step,
  getDrawingHorizontalLine: (v) => FlLine(
    color: Colors.grey.withAlpha(70),
    strokeWidth: 1,
    dashArray: [4, 4],
  ),
);

/// Grafik Realtime Arus Kas Bergaya DANA Statement:
/// Menampilkan kurva Uang Masuk dan Uang Keluar secara terpisah, interaktif dan realtime.
class DanaRealtimeChart extends StatelessWidget {
  final List<String> labels;
  final List<double> ins, outs;
  final int filterMode; // 0: Semua (Dua-duanya), 1: Hanya Uang Masuk, 2: Hanya Uang Keluar

  const DanaRealtimeChart({
    super.key,
    required this.labels,
    required this.ins,
    required this.outs,
    this.filterMode = 0,
  });

  @override
  Widget build(BuildContext context) {
    final mxIn = ins.fold<double>(0, (a, b) => b > a ? b : a);
    final mxOut = outs.fold<double>(0, (a, b) => b > a ? b : a);
    final mx = math.max(mxIn, mxOut);
    final (lo, hi, step) = niceRange(0, mx > 0 ? mx : 100000);

    final showIn = filterMode == 0 || filterMode == 1;
    final showOut = filterMode == 0 || filterMode == 2;

    final bars = <LineChartBarData>[];

    if (showIn) {
      bars.add(
        LineChartBarData(
          spots: [
            for (var i = 0; i < labels.length; i++)
              FlSpot(i.toDouble(), ins[i]),
          ],
          isCurved: true,
          curveSmoothness: 0.3,
          preventCurveOverShooting: true,
          color: kIncColor,
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: FlDotData(
            show: true,
            getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
              radius: 4,
              color: Colors.white,
              strokeWidth: 2.5,
              strokeColor: kIncColor,
            ),
          ),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              colors: [kIncColor.withAlpha(55), kIncColor.withAlpha(5)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
      );
    }

    if (showOut) {
      bars.add(
        LineChartBarData(
          spots: [
            for (var i = 0; i < labels.length; i++)
              FlSpot(i.toDouble(), outs[i]),
          ],
          isCurved: true,
          curveSmoothness: 0.3,
          preventCurveOverShooting: true,
          color: kOutColor,
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: FlDotData(
            show: true,
            getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
              radius: 4,
              color: Colors.white,
              strokeWidth: 2.5,
              strokeColor: kOutColor,
            ),
          ),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              colors: [kOutColor.withAlpha(55), kOutColor.withAlpha(5)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
      );
    }

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (labels.length - 1).toDouble(),
        minY: lo,
        maxY: hi,
        gridData: _grid(step),
        borderData: FlBorderData(
          show: true,
          border: Border(
            bottom: BorderSide(color: Colors.grey.withAlpha(100)),
            left: BorderSide(color: Colors.grey.withAlpha(100)),
          ),
        ),
        titlesData: _titles(labels, step),
        lineTouchData: LineTouchData(
          handleBuiltInTouches: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => const Color(0xFF1E293B),
            getTooltipItems: (spots) {
              if (spots.isEmpty) return [];
              final idx = spots.first.x.toInt();
              final dateStr = (idx >= 0 && idx < labels.length) ? labels[idx] : '';
              final inVal = (idx >= 0 && idx < ins.length) ? ins[idx] : 0.0;
              final outVal = (idx >= 0 && idx < outs.length) ? outs[idx] : 0.0;

              return spots.map((s) {
                if (s.barIndex == 0) {
                  return LineTooltipItem(
                    '$dateStr\n'
                    '↓ Masuk: ${rp(inVal)}\n'
                    '↑ Keluar: ${rp(outVal)}',
                    const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  );
                }
                return null;
              }).whereType<LineTooltipItem>().toList();
            },
          ),
        ),
        lineBarsData: bars,
      ),
    );
  }
}

// 9. Grafik Keuangan
class GrafikScreen extends StatefulWidget {
  const GrafikScreen({super.key});
  @override
  State<GrafikScreen> createState() => _GrafikState();
}

class _GrafikState extends State<GrafikScreen> {
  int p = 1;
  int chartFilter = 0; // 0: Semua, 1: Uang Masuk, 2: Uang Keluar

  Widget _title(String s) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 8),
    child: Text(
      s,
      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
    ),
  );

  Widget _buildDonutCard({
    required String title,
    required String emptyMsg,
    required num total,
    required List<MapEntry<String, num>> entries,
    required bool isIncome,
  }) {
    return Box(
      pad: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: (isIncome ? kIncColor : kOutColor).withAlpha(30),
                child: Icon(
                  isIncome ? Icons.arrow_downward : Icons.arrow_upward,
                  size: 14,
                  color: isIncome ? kIncColor : kOutColor,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty || total <= 0)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  emptyMsg,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ),
            )
          else ...[
            SizedBox(
              height: 190,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 52,
                      sections: [
                        for (final e in entries)
                          PieChartSectionData(
                            value: e.value.toDouble(),
                            color: catOf(e.key, isIncome).$2,
                            radius: 36,
                            showTitle: e.value / total >= 0.07,
                            title: '${(e.value / total * 100).round()}%',
                            titleStyle: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        t('Total'),
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        rp(total),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: isIncome ? kIncColor : kDark,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Column(
                  children: [
                    for (final e in entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Icon(
                              Icons.circle,
                              size: 11,
                              color: catOf(e.key, isIncome).$2,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                t(e.key),
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            Text(
                              rp(e.value),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(
                              width: 48,
                              child: Text(
                                '${(e.value / total * 100).round()}%',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (entries.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Center(
                  child: Text(
                    isIncome
                        ? t('Pendapatan terbesar: {c} ({p}%)', {
                            'c': t(entries.first.key),
                            'p': (entries.first.value / total * 100).round(),
                          })
                        : t('Pengeluaran terbesar: {c} ({p}%)', {
                            'c': t(entries.first.key),
                            'p': (entries.first.value / total * 100).round(),
                          }),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Grafik Keuangan'))),
    body: withTx((all) {
      final now = DateTime.now();
      late DateTime start, end;
      late int n;
      late int Function(DateTime) idx;
      late List<String> labels;
      if (p == 0) {
        final today = DateTime(now.year, now.month, now.day);
        start = today.subtract(const Duration(days: 6));
        end = today.add(const Duration(days: 1));
        n = 7;
        idx = (d) => DateTime(d.year, d.month, d.day).difference(start).inDays;
        labels = [
          for (var i = 0; i < 7; i++) dayShort(start.add(Duration(days: i))),
        ];
      } else if (p == 1) {
        start = DateTime(now.year, now.month, 1);
        end = DateTime(now.year, now.month + 1, 1);
        n = 5;
        idx = (d) => (d.day - 1) ~/ 7;
        labels = [
          for (var i = 1; i <= 5; i++) t('Mg {n}', {'n': i}),
        ];
      } else {
        start = DateTime(now.year, 1, 1);
        end = DateTime(now.year + 1, 1, 1);
        n = 12;
        idx = (d) => d.month - 1;
        labels = [for (var i = 1; i <= 12; i++) monthShort(DateTime(2000, i))];
      }

      final ins = List<double>.filled(n, 0), outs = List<double>.filled(n, 0);
      final byCatExp = <String, num>{};
      final byCatInc = <String, num>{};
      num tin = 0, tout = 0;
      for (final x in all.where(
        (x) => !x.date.isBefore(start) && x.date.isBefore(end),
      )) {
        (x.isIn ? ins : outs)[idx(x.date)] += x.amount.toDouble();
        if (x.isIn) {
          tin += x.amount;
          byCatInc[x.cat] = (byCatInc[x.cat] ?? 0) + x.amount;
        } else {
          tout += x.amount;
          byCatExp[x.cat] = (byCatExp[x.cat] ?? 0) + x.amount;
        }
      }

      final entriesExp = byCatExp.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final entriesInc = byCatInc.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      final empty = tin == 0 && tout == 0;

      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Seg(
            [t('Minggu'), t('Bulan'), t('Tahun')],
            p,
            (v) => setState(() => p = v),
          ),
          const SizedBox(height: 14),

          // DANA Statement Style Summary Cards
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => chartFilter = (chartFilter == 1 ? 0 : 1)),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: chartFilter == 1
                          ? kBlue
                          : (chartFilter == 0 ? const Color(0xFFEBF3FF) : Colors.white),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: chartFilter == 1 ? kBlue : const Color(0xFFBFDBFE),
                        width: chartFilter == 1 ? 2 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: chartFilter == 1
                              ? Colors.white.withOpacity(0.25)
                              : kIncColor,
                          child: const Icon(
                            Icons.arrow_downward,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('Uang Masuk'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: chartFilter == 1
                                      ? Colors.white70
                                      : const Color(0xFF475569),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                rp(tin),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  color: chartFilter == 1
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => chartFilter = (chartFilter == 2 ? 0 : 2)),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: chartFilter == 2
                          ? const Color(0xFFEA580C)
                          : (chartFilter == 0 ? const Color(0xFFFFF7ED) : Colors.white),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: chartFilter == 2 ? const Color(0xFFEA580C) : const Color(0xFFFED7AA),
                        width: chartFilter == 2 ? 2 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: chartFilter == 2
                              ? Colors.white.withOpacity(0.25)
                              : kOutColor,
                          child: const Icon(
                            Icons.arrow_upward,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('Uang Keluar'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: chartFilter == 2
                                      ? Colors.white70
                                      : const Color(0xFF475569),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                rp(tout),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  color: chartFilter == 2
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (empty)
            Box(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Center(
                  child: Text(t('Belum ada data pada periode ini')),
                ),
              ),
            )
          else ...[
            _title(t('Arus Kas Realtime')),
            Box(
              pad: const EdgeInsets.fromLTRB(8, 16, 14, 12),
              child: Column(
                children: [
                  SizedBox(
                    height: 230,
                    child: DanaRealtimeChart(
                      labels: labels,
                      ins: ins,
                      outs: outs,
                      filterMode: chartFilter,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.circle, size: 10, color: kIncColor),
                      Text(' ${t('Uang Masuk')}     ', style: const TextStyle(fontSize: 11)),
                      const Icon(Icons.circle, size: 10, color: kOutColor),
                      Text(' ${t('Uang Keluar')}', style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 2 Donut Charts: Pengeluaran & Pendapatan
            _buildDonutCard(
              title: t('Kategori Pengeluaran'),
              emptyMsg: t('Belum ada pengeluaran pada periode ini'),
              total: tout,
              entries: entriesExp,
              isIncome: false,
            ),
            const SizedBox(height: 12),
            _buildDonutCard(
              title: t('Kategori Pendapatan'),
              emptyMsg: t('Belum ada pemasukan pada periode ini'),
              total: tin,
              entries: entriesInc,
              isIncome: true,
            ),
          ],
        ],
      );
    }),
  );
}
