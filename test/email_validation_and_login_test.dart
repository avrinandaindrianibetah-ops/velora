import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velora/core/utils/email_validation_helper.dart';
import 'package:velora/screens/shared/login_screen.dart';
import 'package:velora/services/bulk_user_import_service.dart';

void main() {
  group('EmailValidationHelper — deteksi salah ketik & format email', () {
    test('mendeteksi typo domain umum seperti hmail.com, gmial.com, gmail,com, yaho.com', () {
      final hmail = EmailValidationHelper.detectDomainTypo('nanda@hmail.com');
      expect(hmail, isNotNull);
      expect(hmail!.suggestedEmail, 'nanda@gmail.com');
      expect(hmail.typoDomain, 'hmail.com');
      expect(hmail.suggestedDomain, 'gmail.com');

      expect(
        EmailValidationHelper.detectDomainTypo('budi@gmial.com')?.suggestedEmail,
        'budi@gmail.com',
      );
      expect(
        EmailValidationHelper.detectDomainTypo('ani@gamil.com')?.suggestedEmail,
        'ani@gmail.com',
      );
      expect(
        EmailValidationHelper.detectDomainTypo('siswa@gmail.con')?.suggestedEmail,
        'siswa@gmail.com',
      );
      expect(
        EmailValidationHelper.detectDomainTypo('nanda@gmail,com')?.suggestedEmail,
        'nanda@gmail.com',
      );
      expect(
        EmailValidationHelper.detectDomainTypo('guru@yaho.com')?.suggestedEmail,
        'guru@yahoo.com',
      );
      expect(
        EmailValidationHelper.detectDomainTypo('admin@outlok.com')?.suggestedEmail,
        'admin@outlook.com',
      );
      expect(
        EmailValidationHelper.detectDomainTypo('siswa@belajr.id')?.suggestedEmail,
        'siswa@belajar.id',
      );
    });

    test('tidak memberi false positive pada domain valid yang terdaftar', () {
      expect(EmailValidationHelper.detectDomainTypo('nanda@gmail.com'), isNull);
      expect(EmailValidationHelper.detectDomainTypo('guru@yahoo.co.id'), isNull);
      expect(EmailValidationHelper.detectDomainTypo('siswa@sma.belajar.id'), isNull);
      expect(
        EmailValidationHelper.detectDomainTypo('admin@velora.sman2tondano.sch.id'),
        isNull,
      );
      expect(EmailValidationHelper.detectDomainTypo('wali@outlook.com'), isNull);
    });

    test('validateFormat menolak typo domain ketika rejectDomainTypo aktif', () {
      final String? errTypo = EmailValidationHelper.validateFormat(
        'nanda@hmail.com',
        minLocalLength: 5,
        rejectDomainTypo: true,
      );
      expect(errTypo, isNotNull);
      expect(errTypo, contains('Salah memasukkan email'));
      expect(errTypo, contains('@hmail.com'));

      expect(
        EmailValidationHelper.validateFormat(
          'nanda@gmail.com',
          minLocalLength: 5,
          rejectDomainTypo: true,
        ),
        isNull,
      );

      expect(
        EmailValidationHelper.validateFormat('nanda @gmail.com'),
        contains('spasi'),
      );
      expect(
        EmailValidationHelper.validateFormat('nanda@gmail,com'),
        contains('koma'),
      );
    });

    test('BulkUserImportService menolak baris CSV dengan email typo hmail.com', () {
      final BulkImportParseResult result =
          BulkUserImportService.parseAndValidateCsv(
        csvContent:
            'Nama Lengkap,NISN,Email,Kelas,Tahun Ajaran,Semester\n'
            'Nanda Pratama,0091234567,nanda@hmail.com,Kelas X,2026/2027,Ganjil\n',
        existingEmails: const <String>{},
        existingNisns: const <String>{},
      );
      expect(result.validCount, 0);
      expect(result.errorCount, 1);
      expect(result.rows.first.errors.join(' '), contains('@hmail.com'));
    });
  });

  group('LoginScreen — peringatan salah email & identifikasi kesalahan spesifik', () {
    testWidgets(
      'menampilkan peringatan inline profesional saat salah memasukkan domain email tanpa kotak saran kuning',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1366, 768);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
        await tester.pump();

        final Finder emailField = find.byType(TextFormField).first;
        await tester.enterText(emailField, 'nanda@hmail.com');
        await tester.pump();

        expect(
          find.byKey(const ValueKey<String>('login_email_error')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Salah memasukkan email'),
          findsOneWidget,
        );
        expect(find.textContaining('Perbaiki ke'), findsNothing);

        // Setelah diperbaiki ke domain benar, peringatan langsung hilang
        await tester.enterText(emailField, 'nanda@gmail.com');
        await tester.pump();
        expect(
          find.byKey(const ValueKey<String>('login_email_error')),
          findsNothing,
        );

        await tester.pump(const Duration(seconds: 4));
      },
    );

    testWidgets(
      'mengenali secara spesifik kolom Email kosong, format salah (hh / koma), dan Kata Sandi terlalu pendek',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1366, 768);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
        await tester.pump();

        // 1. Klik Masuk saat kosong -> tandai kedua kolom secara ringkas
        await tester.tap(find.text('Masuk'));
        await tester.pump();
        expect(find.text('Masukkan alamat email Anda.'), findsOneWidget);
        expect(find.text('Masukkan kata sandi Anda.'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('login_error_banner')),
          findsNothing,
        );

        // 2. Masukkan teks bukan email ('hh') + sandi valid -> peringatan ringkas 1 baris
        await tester.enterText(find.byType(TextFormField).first, 'hh');
        await tester.enterText(find.byType(TextFormField).last, 'Velora2026!');
        await tester.pump();
        await tester.tap(find.text('Masuk'));
        await tester.pump();
        expect(find.text('Masukkan alamat email yang valid.'), findsOneWidget);

        // 3. Perbaiki email valid + masukkan sandi terlalu pendek -> tandai khusus kolom Kata Sandi
        await tester.enterText(
          find.byType(TextFormField).first,
          'nanda@gmail.com',
        );
        await tester.enterText(find.byType(TextFormField).last, '123');
        await tester.pump();
        await tester.tap(find.text('Masuk'));
        await tester.pump();
        expect(find.text('Kata sandi minimal 6 karakter.'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('login_email_error')),
          findsNothing,
        );

        await tester.pump(const Duration(seconds: 4));
      },
    );
  });
}
