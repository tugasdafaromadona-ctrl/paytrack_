import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme.dart';
import '../data.dart';
import '../l10n.dart';
import '../notif.dart';
import 'shell.dart';

/// Dinaikkan setelah email terverifikasi agar AuthGate langsung membuka Beranda.
final authRefresh = ValueNotifier<int>(0);

/// Pesan hijau di halaman login (mis. setelah email berhasil diverifikasi) + email yang diisi otomatis.
final loginNotice = ValueNotifier<String?>(null);
String pendingEmail = '';

/// True saat proses daftar email berjalan: AuthGate menahan tampilan supaya
/// Beranda tidak sempat terbuka sebelum pengguna kembali ke halaman login.
final registering = ValueNotifier<bool>(false);

final _emailRe = RegExp(r'^[\w.+\-]+@[\w\-]+(\.[\w\-]+)+$');
bool validEmail(String s) => _emailRe.hasMatch(s.trim());

String authMsg(FirebaseAuthException e) {
  switch (e.code) {
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-credential':
      return t('Email atau password salah');
    case 'email-already-in-use':
      return t('Email sudah terdaftar');
    case 'weak-password':
      return t('Password minimal 6 karakter');
    case 'invalid-email':
      return t('Format email tidak valid');
    case 'too-many-requests':
      return t('Terlalu banyak percobaan. Coba lagi beberapa saat lagi');
    case 'network-request-failed':
      return t('Tidak ada koneksi internet');
    case 'requires-recent-login':
      return t('Sesi sudah lama. Silakan login ulang lalu coba lagi');
    default:
      return e.message ?? e.code;
  }
}

/// Pengaturan tautan verifikasi. URL harus berada di domain yang diizinkan Firebase
/// (Authentication > Settings > Authorized domains).
final _verifySettings = ActionCodeSettings(
  url: 'https://paytrack-457e3.firebaseapp.com',
  handleCodeInApp: false,
  androidPackageName: 'com.paytrack.paytrack',
  androidInstallApp: false,
);

const _kLastSent = 'verify_last_sent_';
const _kMinGapSec = 60;

/// Sisa detik jeda sebelum email verifikasi boleh dikirim lagi (0 = boleh kirim).
Future<int> verifyCooldownLeft(String uid) async {
  final p = await SharedPreferences.getInstance();
  final last = p.getInt('$_kLastSent$uid') ?? 0;
  final diff = DateTime.now().millisecondsSinceEpoch - last;
  final left = _kMinGapSec - (diff ~/ 1000);
  return left > 0 ? left : 0;
}

/// Kirim email verifikasi dengan jeda minimal agar tidak terkena pembatasan Firebase.
/// Mengembalikan null jika berhasil, atau pesan error.
Future<String?> sendVerification(User u, {bool force = false}) async {
  if (!force && await verifyCooldownLeft(u.uid) > 0) return null;
  try {
    await u.sendEmailVerification(_verifySettings);
  } on FirebaseAuthException catch (e) {
    // Jika URL lanjutan ditolak (domain belum diizinkan), coba tanpa pengaturan tambahan.
    if (e.code == 'unauthorized-continue-uri' ||
        e.code == 'invalid-continue-uri' ||
        e.code == 'missing-continue-uri') {
      try {
        await u.sendEmailVerification();
      } on FirebaseAuthException catch (e2) {
        return authMsg(e2);
      } catch (e2) {
        return e2.toString();
      }
    } else {
      return authMsg(e);
    }
  } catch (e) {
    return e.toString();
  }
  final p = await SharedPreferences.getInstance();
  await p.setInt('$_kLastSent${u.uid}', DateTime.now().millisecondsSinceEpoch);
  return null;
}

/// Login dengan akun Google. Mengembalikan null bila berhasil atau dibatalkan,
/// atau pesan error. Akun Google sudah terverifikasi, jadi langsung masuk Beranda.
Future<String?> signInWithGoogle() async {
  try {
    if (kIsWeb) {
      final provider = GoogleAuthProvider()
        ..setCustomParameters({'prompt': 'select_account'});
      await FirebaseAuth.instance.signInWithPopup(provider);
    } else if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      final g = GoogleSignIn();
      await g.signOut(); // supaya pilihan akun selalu muncul
      final acc = await g.signIn();
      if (acc == null) return null; // dibatalkan pengguna
      final a = await acc.authentication;
      await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(
          accessToken: a.accessToken,
          idToken: a.idToken,
        ),
      );
    } else {
      return t('Login Google belum didukung di perangkat ini');
    }
    await Db.ensureProfile();
    return null;
  } on FirebaseAuthException catch (e) {
    if (e.code == 'popup-closed-by-user' ||
        e.code == 'cancelled-popup-request') {
      return null;
    }
    return authMsg(e);
  } catch (e) {
    debugPrint('Login Google gagal: $e');
    return t('Login Google gagal. Coba lagi');
  }
}

/// Logo Google empat warna, digambar langsung (tanpa file gambar).
class _GoogleLogo extends StatelessWidget {
  final double size = 22;
  const _GoogleLogo();
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GooglePainter());
}

class _GooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * 0.2;
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - w / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    double rad(double d) => d * 3.1415926535 / 180;
    void arc(double from, double sweep, Color col) => canvas.drawArc(
      rect,
      rad(from),
      rad(sweep),
      false,
      Paint()
        ..color = col
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.butt,
    );
    arc(225, 90, const Color(0xFFEA4335)); // merah (atas)
    arc(135, 90, const Color(0xFFFBBC05)); // kuning (kiri)
    arc(45, 90, const Color(0xFF34A853)); // hijau (bawah)
    arc(0, 45, const Color(0xFF4285F4)); // biru (kanan bawah)
    canvas.drawRect(
      Rect.fromLTWH(c.dx, c.dy - w / 2, r + w / 2, w),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Verifikasi ulang identitas pengguna Google (dipakai sebelum hapus akun).
/// Mengembalikan null jika berhasil, '' jika dibatalkan, atau pesan error.
Future<String?> reauthWithGoogle(User u) async {
  try {
    if (kIsWeb) {
      await u.reauthenticateWithPopup(
        GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}),
      );
    } else if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      final g = GoogleSignIn();
      await g.signOut(); // supaya pilihan akun selalu muncul
      final acc = await g.signIn();
      if (acc == null) return ''; // dibatalkan pengguna
      final a = await acc.authentication;
      await u.reauthenticateWithCredential(
        GoogleAuthProvider.credential(
          accessToken: a.accessToken,
          idToken: a.idToken,
        ),
      );
    } else {
      return t('Login Google belum didukung di perangkat ini');
    }
    return null;
  } on FirebaseAuthException catch (e) {
    if (e.code == 'popup-closed-by-user' ||
        e.code == 'cancelled-popup-request') {
      return '';
    }
    return authMsg(e);
  } catch (e) {
    debugPrint('Verifikasi ulang Google gagal: $e');
    return t('Login Google gagal. Coba lagi');
  }
}

Widget _spin() => const SizedBox(
  height: 20,
  width: 20,
  child: CircularProgressIndicator(strokeWidth: 2),
);

// 1. Splash
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashState();
}

class _SplashState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const AuthGate()),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1560E8), Color(0xFF0B3FB0)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Image.asset('assets/logo.png', width: 170),
          ),
          const SizedBox(height: 20),
          Text(
            t('Kelola Keuangan, Raih Mimpi'),
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
        ],
      ),
    ),
  );
}

/// Belum login -> Login. Login tapi email belum diverifikasi -> Verifikasi.
/// Sudah terverifikasi -> Beranda.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.userChanges(),
    builder: (_, s) => ValueListenableBuilder<bool>(
      valueListenable: registering,
      builder: (_, reg, __) => ValueListenableBuilder<int>(
        valueListenable: authRefresh,
        builder: (_, __, ___) {
          if (reg || s.connectionState == ConnectionState.waiting) {
            return Scaffold(body: loader());
          }
          final u = FirebaseAuth.instance.currentUser;
          if (u == null) return const LoginScreen();
          return const MainShell();
        },
      ),
    ),
  );
}

// 2. Login
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  late final TextEditingController email = TextEditingController(
    text: pendingEmail,
  );
  final pass = TextEditingController();
  bool busy = false, gBusy = false;

  Future<void> loginGoogle() async {
    setState(() => gBusy = true);
    loginNotice.value = null;
    final err = await signInWithGoogle();
    if (mounted) {
      setState(() => gBusy = false);
      if (err != null) toast(context, err);
    }
  }

  Future<void> login() async {
    if (!validEmail(email.text) || pass.text.isEmpty) {
      toast(context, t('Isi email yang valid dan password'));
      return;
    }
    setState(() => busy = true);
    loginNotice.value = null;
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.text.trim(),
        password: pass.text,
      );
      try {
        await Db.ensureProfile();
      } catch (_) {}
    } on FirebaseAuthException catch (e) {
      if (mounted) toast(context, authMsg(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.06),
                          blurRadius: 18,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Image.asset('assets/logo.png', height: 110),
                  ),
                ),
                const SizedBox(height: 20),
                Center(
                  child: Column(
                    children: [
                      Text(
                        t('Masuk ke Akun'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t('Silakan login untuk melanjutkan'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                ValueListenableBuilder<String?>(
                  valueListenable: loginNotice,
                  builder: (_, msg, __) => msg == null
                      ? const SizedBox(height: 16)
                      : Container(
                          margin: const EdgeInsets.only(top: 14, bottom: 4),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: kGreen.withAlpha(28),
                            border: Border.all(color: kGreen),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle, color: kGreen),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  msg,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                AppField(
                  email,
                  'Email',
                  icon: Icons.mail_outline,
                  type: TextInputType.emailAddress,
                ),
                const SizedBox(height: 12),
                AppField(
                  pass,
                  'Password',
                  icon: Icons.lock_outline,
                  pass: true,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => go(
                      context,
                      ForgotPasswordScreen(initialEmail: email.text),
                    ),
                    child: Text(t('Lupa password?')),
                  ),
                ),
                ElevatedButton(
                  onPressed: busy ? null : login,
                  child: busy ? _spin() : Text(t('Login')),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          t('atau'),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: (busy || gBusy) ? null : loginGoogle,
                  icon: gBusy ? _spin() : const _GoogleLogo(),
                  label: Text(t('Masuk dengan Google')),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      t('Belum punya akun?'),
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    TextButton(
                      onPressed: () => go(context, const RegisterScreen()),
                      child: Text(
                        t('Daftar'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

// 3. Register -> kirim email verifikasi -> (otomatis) Beranda setelah terverifikasi
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegState();
}

class _RegState extends State<RegisterScreen> {
  final name = TextEditingController(),
      email = TextEditingController(),
      pass = TextEditingController();
  bool busy = false, gBusy = false;

  Future<void> registerGoogle() async {
    setState(() => gBusy = true);
    final err = await signInWithGoogle();
    if (!mounted) return;
    setState(() => gBusy = false);
    if (err != null) {
      toast(context, err);
    } else if (FirebaseAuth.instance.currentUser != null) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  Future<void> register() async {
    if (name.text.trim().isEmpty) return toast(context, t('Nama wajib diisi'));
    if (!validEmail(email.text))
      return toast(context, t('Format email tidak valid'));
    if (pass.text.length < 6)
      return toast(context, t('Password minimal 6 karakter'));
    setState(() => busy = true);
    registering.value = true; // tahan AuthGate sampai kembali ke halaman login
    try {
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email.text.trim(),
        password: pass.text,
      );
      // Akun sudah terbuat. Langkah berikut tidak boleh menggagalkan pendaftaran.
      try {
        await cred.user!.updateDisplayName(name.text.trim());
      } catch (e) {
        debugPrint('updateDisplayName gagal: $e');
      }
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(cred.user!.uid)
            .set({
              'name': name.text.trim(),
              'email': email.text.trim(),
              'phone': '',
              'balance': 0,
              'createdAt': FieldValue.serverTimestamp(),
            });
      } catch (e) {
        debugPrint('Simpan profil gagal: $e');
        try {
          await Db.ensureProfile();
        } catch (_) {}
      }
      // Keluar, lalu minta pengguna login dengan email dan password yang baru dibuat.
      await FirebaseAuth.instance.signOut();
      pendingEmail = email.text.trim();
      loginNotice.value = t(
        'Akun berhasil dibuat! Silakan login dengan email dan password Anda.',
      );
      registering.value = false;
      authRefresh.value++;
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on FirebaseAuthException catch (e) {
      registering.value = false;
      if (mounted) {
        toast(context, authMsg(e));
        setState(() => busy = false);
      }
    } catch (e) {
      registering.value = false;
      if (mounted) {
        toast(context, e.toString());
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('Daftar Akun'),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                t('Buat akun baru untuk mulai menggunakan PayTrack'),
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: (busy || gBusy) ? null : registerGoogle,
                icon: gBusy ? _spin() : const _GoogleLogo(),
                label: Text(t('Daftar dengan Google')),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    const Expanded(child: Divider()),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        t('atau daftar dengan email'),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                    const Expanded(child: Divider()),
                  ],
                ),
              ),
              AppField(name, 'Nama Lengkap', icon: Icons.person_outline),
              const SizedBox(height: 12),
              AppField(
                email,
                'Email',
                icon: Icons.mail_outline,
                type: TextInputType.emailAddress,
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  t(
                    'Gunakan email yang kamu ingat, untuk login dan reset password.',
                  ),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              const SizedBox(height: 12),
              AppField(pass, 'Password', icon: Icons.lock_outline, pass: true),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: (busy || gBusy) ? null : register,
                child: busy ? _spin() : Text(t('Daftar')),
              ),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(t('Sudah punya akun? Login')),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// 4. Verifikasi email
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});
  @override
  State<VerifyEmailScreen> createState() => _VerifyState();
}

class _VerifyState extends State<VerifyEmailScreen>
    with WidgetsBindingObserver {
  Timer? _poll, _cd;
  int cooldown = 0;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _poll = Timer.periodic(
      const Duration(seconds: 3),
      (_) => check(silent: true),
    );
    _autoSend();
  }

  // Saat login dengan akun yang belum terverifikasi, kirim email otomatis
  // (dilewati bila baru saja dikirim, supaya tidak terkena batas Firebase).
  Future<void> _autoSend() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    final left = await verifyCooldownLeft(u.uid);
    if (left > 0) {
      if (mounted) _startCooldown(left);
      return;
    }
    final err = await sendVerification(u);
    if (!mounted) return;
    if (err == null) {
      _startCooldown();
      toast(context, t('Email verifikasi dikirim. Cek Kotak Masuk atau Spam'));
    } else {
      toast(context, err);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _cd?.cancel();
    super.dispose();
  }

  // Saat pengguna kembali ke aplikasi dari email/browser, langsung cek verifikasi.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check(silent: true);
  }

  Future<void> check({bool silent = false}) async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    try {
      await u.reload();
      final fresh = FirebaseAuth.instance.currentUser;
      if (fresh != null && fresh.emailVerified) {
        if (_done) return; // sedang diproses oleh pemanggil lain
        _done = true;
        _poll?.cancel();
        final mail = fresh.email ?? '';
        try {
          await Db.ensureProfile();
          await Notif.showInstant(
            t('Verifikasi Berhasil! 🎉'),
            t('Email berhasil diverifikasi! Silakan login dengan akun Anda.'),
          );
        } catch (e) {
          debugPrint('Pasca-verifikasi gagal: $e');
        }
        // Keluar dulu, lalu pengguna login ulang dengan email & password.
        pendingEmail = mail;
        loginNotice.value = t(
          'Email berhasil diverifikasi! Silakan login dengan akun Anda.',
        );
        await FirebaseAuth.instance.signOut();
        authRefresh.value++;
        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const AuthGate()),
            (route) => false,
          );
        }
        return;
      }
    } catch (e) {
      debugPrint('Cek verifikasi gagal: $e');
    }
    if (!silent && mounted)
      toast(
        context,
        t(
          'Email belum terverifikasi. Buka tautan di email Anda lalu coba lagi',
        ),
      );
  }

  void _startCooldown([int sec = 60]) {
    setState(() => cooldown = sec);
    _cd?.cancel();
    _cd = Timer.periodic(const Duration(seconds: 1), (tm) {
      if (!mounted) {
        tm.cancel();
        return;
      }
      setState(() => cooldown--);
      if (cooldown <= 0) tm.cancel();
    });
  }

  Future<void> resend() async {
    if (cooldown > 0) return;
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    final err = await sendVerification(u, force: true);
    if (!mounted) return;
    if (err == null) {
      await Notif.showInstant(
        t('Email Verifikasi Dikirim Ulang ✉️'),
        t(
          'Tautan verifikasi telah dikirim ulang. Periksa kotak masuk atau spam email Anda.',
        ),
      );
      if (!mounted) return;
      toast(context, t('Email verifikasi dikirim ulang'));
      _startCooldown();
    } else {
      toast(context, err);
      if (err == t('Terlalu banyak percobaan. Coba lagi beberapa saat lagi')) {
        _startCooldown(120);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mail = FirebaseAuth.instance.currentUser?.email ?? '';
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const SizedBox(height: 24),
              const CircleAvatar(
                radius: 44,
                backgroundColor: Color(0x261560E8),
                child: Icon(
                  Icons.mark_email_unread_outlined,
                  size: 44,
                  color: kBlue,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                t('Verifikasi Email Anda'),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                t('Kami mengirim tautan verifikasi ke'),
                textAlign: TextAlign.center,
              ),
              Text(
                mail,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: kBlue,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                t(
                  'Buka email Anda (cek juga folder Spam), klik tautannya, lalu kembali ke aplikasi ini. Setelah terverifikasi, Anda akan diminta login dengan email dan password.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 28),
              ElevatedButton(
                onPressed: () => check(),
                child: Text(t('Saya Sudah Verifikasi')),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: cooldown > 0 ? null : resend,
                child: Text(
                  cooldown > 0
                      ? t('Kirim ulang dalam {s} dtk', {'s': cooldown})
                      : t('Kirim Ulang Email'),
                ),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                child: Text(t('Keluar / Ganti Akun')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// 5. Lupa password
class ForgotPasswordScreen extends StatefulWidget {
  final String initialEmail;
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotState();
}

class _ForgotState extends State<ForgotPasswordScreen> {
  late final TextEditingController email = TextEditingController(
    text: widget.initialEmail,
  );
  bool busy = false, sent = false;

  Future<void> send() async {
    if (!validEmail(email.text))
      return toast(context, t('Format email tidak valid'));
    setState(() => busy = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: email.text.trim(),
      );
      await Notif.showInstant(
        t('Link Reset Password Dikirim 🔑'),
        t('Tautan untuk mengatur ulang kata sandi telah dikirim ke {e}.', {
          'e': email.text.trim(),
        }),
      );
      if (mounted) setState(() => sent = true);
    } on FirebaseAuthException catch (e) {
      if (mounted) toast(context, authMsg(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Lupa Password'))),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: sent
          ? Column(
              children: [
                const SizedBox(height: 20),
                const CircleAvatar(
                  radius: 40,
                  backgroundColor: kGreen,
                  child: Icon(Icons.check, color: Colors.white, size: 44),
                ),
                const SizedBox(height: 18),
                Text(
                  t('Tautan reset password dikirim'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  t(
                    'Jika {e} terdaftar, tautan untuk membuat password baru sudah dikirim. Cek Kotak Masuk dan folder Spam.',
                    {'e': email.text.trim()},
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(t('Kembali ke Login')),
                ),
                TextButton(
                  onPressed: () => setState(() => sent = false),
                  child: Text(t('Kirim ulang')),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t(
                    'Masukkan email akun Anda. Kami akan mengirim tautan untuk membuat password baru.',
                  ),
                ),
                const SizedBox(height: 18),
                AppField(
                  email,
                  'Email',
                  icon: Icons.mail_outline,
                  type: TextInputType.emailAddress,
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: busy ? null : send,
                  child: busy ? _spin() : Text(t('Kirim Tautan Reset')),
                ),
              ],
            ),
    ),
  );
}
