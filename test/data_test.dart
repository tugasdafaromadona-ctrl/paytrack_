import 'package:flutter_test/flutter_test.dart';
import 'package:paytrack/data.dart';

void main() {
  group('Level & XP', () {
    test('memakai ambang level yang sama di seluruh aplikasi', () {
      expect(levelFor(270), 2);
      expect(levelFloor(2), 150);
      expect(levelNext(2), 400);
    });

    test('naik level pada ambang XP yang ditetapkan', () {
      expect(levelFor(0), 1);
      expect(levelFor(149), 1);
      expect(levelFor(150), 2);
      expect(levelFor(400), 3);
      expect(levelFor(850), 4);
      expect(levelFor(1500), 5);
    });
  });

  group('Skor keuangan', () {
    test('data transaksi masih sedikit: skor awal "Mulai Melangkah"', () {
      final h = calculateHealthScore(
        income: 100000,
        expense: 10000,
        balance: 90000,
        txCount: 2,
      );
      expect(h.score, 75);
      expect(h.status, 'Mulai Melangkah');
    });
  });
}
