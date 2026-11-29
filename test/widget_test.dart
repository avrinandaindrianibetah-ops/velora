import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Import layar login VELORA
import 'package:velora/screens/shared/login_screen.dart';

void main() {
  testWidgets('Login Screen UI smoke test', (WidgetTester tester) async {
    // 1. Render halaman Login dibungkus dengan MaterialApp agar aman dari error Firebase
    await tester.pumpWidget(
      const MaterialApp(
        home: LoginScreen(),
      ),
    );

    // 2. Verifikasi apakah teks dan elemen UI aplikasi VELORA muncul di layar
    expect(find.text('Velora'), findsWidgets);
    expect(find.text('Presensi Kuliah, Lebih Mudah'), findsOneWidget);
    
    // 3. Verifikasi apakah kolom input dan tombol masuk tersedia
    expect(find.text('NIM / Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
  });
}