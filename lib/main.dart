import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';
import 'firebase_options.dart';
import 'splash.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in [
      ('Amiri', 'Amiri-OFL.txt'),
      ('Poppins', 'Poppins-OFL.txt'),
    ]) {
      final text = await rootBundle.loadString('assets/fonts/$file');
      yield LicenseEntryWithLineBreaks([name], text);
    }
  });
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Nasehat yang pernah dimuat tetap bisa dibaca tanpa internet.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
  );
  runApp(
    NasehatApp(
      store: Store(FirebaseBackend(), await SharedPreferences.getInstance()),
    ),
  );
}

final _messenger = GlobalKey<ScaffoldMessengerState>();

class NasehatApp extends StatelessWidget {
  const NasehatApp({
    super.key,
    required this.store,
    this.splash = const Duration(milliseconds: 1600),
  });

  final Store store;

  /// Lama minimal layar logo saat aplikasi dibuka.
  final Duration splash;

  @override
  Widget build(BuildContext context) {
    store.onLateError = (message) =>
        _messenger.currentState?.showSnackBar(SnackBar(content: Text(message)));
    return MaterialApp(
      scaffoldMessengerKey: _messenger,
      title: 'NasehatKu',
      debugShowCheckedModeBanner: false,
      // Teks bawaan (halaman lisensi, tombol kembali, dll.) dalam bahasa Indonesia.
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: appTheme(),
      // Di layar lebar (web), lebar aplikasi dibatasi seperti HP.
      builder: (context, child) => ColoredBox(
        color: sand,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: child,
          ),
        ),
      ),
      home: SplashGate(store: store, minimum: splash),
    );
  }
}
