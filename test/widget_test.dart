import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:audico/main.dart';

Future<void> tap(WidgetTester t, String text) async {
  final f = find.text(text).last;
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> guest(WidgetTester t) async {
  await t.pumpWidget(const AudiCoApp());
  await tap(t, 'Jelajahi demo');
}

void main() {
  testWidgets('small screen flows do not overflow and search filters work', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await guest(t);
    expect(t.takeException(), isNull);
    await tap(t, 'Marketplace');
    await tap(t, 'Sci-fi');
    expect(find.text('Cyberpunk City'), findsOneWidget);
    expect(find.text('Horror Ambience'), findsNothing);
    await tap(t, 'Cyberpunk City');
    expect(find.text('Preview belum tersedia'), findsOneWidget);
    expect(t.takeException(), isNull);
    await tap(t, 'Beli • Rp24.000');
    expect(t.takeException(), isNull, reason: 'checkout fits');
    await tap(t, 'Bayar sekarang');
    expect(t.takeException(), isNull);
    await tap(t, 'Batal');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'Semua');
    await t.enterText(find.byType(TextField), 'nothing');
    await t.pumpAndSettle();
    expect(find.text('Tidak ada sound pack yang cocok.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('cancel payment leaves only a pending order', (t) async {
    await guest(t);
    await tap(t, 'Marketplace');
    await tap(t, 'Forest Calm');
    await tap(t, 'Beli • Rp12.000');
    await tap(t, 'Bayar sekarang');
    await tap(t, 'Batal');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'Riwayat');
    expect(find.text('Pending • QRIS'), findsOneWidget);
    await tap(t, 'Berhasil');
    expect(find.text('Belum ada transaksi'), findsOneWidget);
  });
  testWidgets('login visibility unavailable providers and profile editing', (
    t,
  ) async {
    await t.pumpWidget(const AudiCoApp());
    await tap(t, 'Sudah punya akun? Masuk');
    await tap(t, 'Lupa kata sandi?');
    expect(find.text('Pemulihan belum tersedia'), findsOneWidget);
    await tap(t, 'Mengerti');
    await tap(t, 'Lanjutkan dengan Google');
    expect(find.text('Google belum tersedia'), findsOneWidget);
    await tap(t, 'Mengerti');
    await t.enterText(find.byKey(const Key('email')), 'reader@example.com');
    await t.enterText(find.byKey(const Key('password')), 'demopass');
    await t.ensureVisible(find.byKey(const Key('password')));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.visibility_outlined));
    await t.pump();
    expect(find.byTooltip('Sembunyikan kata sandi'), findsOneWidget);
    await tap(t, 'Masuk');
    await tap(t, 'Lanjutkan demo tanpa izin');
    await tap(t, 'Profil');
    expect(find.text('reader@example.com'), findsOneWidget);
    await tap(t, 'Edit profil');
    await t.enterText(find.byType(TextFormField).first, 'New Reader');
    await tap(t, 'Simpan perubahan');
    expect(find.text('New Reader'), findsOneWidget);
  });
  testWidgets('profile subscription offline and logout are connected', (
    t,
  ) async {
    await guest(t);
    await tap(t, 'Profil');
    await tap(t, 'Langganan AudiCo PRO');
    expect(find.text('Rp29.000 / bulan'), findsOneWidget);
    await tap(t, 'Coba PRO • simulasi');
    await tap(t, 'Bayar sekarang');
    await tap(t, 'Simulasikan berhasil');
    expect(find.text('Selamat datang di PRO!'), findsOneWidget);
    await tap(t, 'Kembali ke beranda');
    expect(find.text('AudiCo PRO • demo'), findsOneWidget);
    await tap(t, 'Profil');
    await tap(t, 'Mode offline');
    expect(find.text('Kamu sedang offline'), findsOneWidget);
    expect(find.text('Forest.mp3'), findsOneWidget);
    await tap(t, 'Coba lagi');
    expect(find.text('Simulasi offline dinonaktifkan'), findsOneWidget);
    await tap(t, 'Kembali');
    await tap(t, 'Keluar');
    await tap(t, 'Ya, keluar');
    expect(find.text('Komikmu punya suara.'), findsOneWidget);
    await tap(t, 'Jelajahi demo');
    await tap(t, 'Riwayat');
    expect(find.text('Belum ada transaksi'), findsOneWidget);
  });
  testWidgets('pack checkout creates pending then successful demo history', (
    t,
  ) async {
    await guest(t);
    await tap(t, 'Marketplace');
    await tap(t, 'Horror Ambience');
    expect(find.text('Detail Sound Pack'), findsOneWidget);
    await tap(t, 'Beli • Rp19.000');
    expect(find.text('Pembayaran'), findsOneWidget);
    await tap(t, 'E-Wallet');
    await tap(t, 'Bayar sekarang');
    expect(find.text('Konfirmasi simulasi'), findsOneWidget);
    await tap(t, 'Simulasikan berhasil');
    expect(find.text('Pembayaran berhasil!'), findsOneWidget);
    await tap(t, 'Lihat riwayat');
    expect(find.text('Berhasil • E-Wallet'), findsOneWidget);
    await tap(t, 'Pending');
    expect(find.text('Belum ada transaksi'), findsOneWidget);
  });
  testWidgets('welcome registration validates and preserves identity', (
    t,
  ) async {
    await t.pumpWidget(const AudiCoApp());
    expect(find.text('Komikmu punya suara.'), findsOneWidget);
    await tap(t, 'Mulai sekarang');
    await t.enterText(find.byKey(const Key('name')), 'Ariel');
    await t.enterText(find.byKey(const Key('email')), 'bad');
    await t.enterText(find.byKey(const Key('password')), 'short');
    await tap(t, 'Buat akun');
    expect(find.text('Masukkan email yang valid.'), findsOneWidget);
    expect(find.text('Minimal 8 karakter.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('email')), 'ariel@example.com');
    await t.enterText(find.byKey(const Key('password')), 'demopass');
    await tap(t, 'Buat akun');
    expect(find.text('Siapkan AudiCo'), findsOneWidget);
    await tap(t, 'Lanjutkan demo tanpa izin');
    await tap(t, 'Profil');
    expect(find.text('ariel@example.com'), findsOneWidget);
  });

  testWidgets('home shows daily free quota and AI server latency', (t) async {
    await guest(t);
    expect(find.text('Sesi AI kamu'), findsOneWidget);
    expect(find.text('15 menit / hari'), findsOneWidget);
    expect(find.text('Sesi belum dimulai'), findsOneWidget);
    expect(find.text('Aktifkan scan'), findsOneWidget);
    expect(find.text('Server AI'), findsOneWidget);
    expect(find.text('Latensi'), findsOneWidget);
    await tap(t, 'Aktifkan scan');
    expect(find.text('Scan aktif'), findsOneWidget);
    expect(find.text('Mengirim frame ke Server AI'), findsOneWidget);
  });

  testWidgets('pro home shows unlimited daily quota', (t) async {
    await guest(t);
    await tap(t, 'Profil');
    await tap(t, 'Langganan AudiCo PRO');
    await tap(t, 'Coba PRO • simulasi');
    await tap(t, 'Bayar sekarang');
    await tap(t, 'Simulasikan berhasil');
    await tap(t, 'Kembali ke beranda');
    expect(find.text('Tanpa batas / hari'), findsOneWidget);
    expect(find.text('AudiCo PRO • demo'), findsOneWidget);
  });
}
