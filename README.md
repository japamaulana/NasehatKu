# NasehatKu

Aplikasi kumpulan nasehat dari para mubaligh: dalil (teks Arab, terjemahan, sumber, cerita), penjelasan, konteks, dan yang bisa diamalkan. Pembaca tidak perlu akun; hanya mubaligh yang terdaftar yang bisa menulis.

- Android: APK dibagikan langsung (tidak lewat Play Store).
- iPhone: versi web di https://nasehatku.web.app, dipasang lewat Safari → "Tambahkan ke Layar Utama".

## Teknologi

Flutter, Firebase Auth (email), Cloud Firestore, Firebase Hosting.

## Menjalankan

```sh
flutter pub get
flutter run
flutter test
```

## Rilis

1. Naikkan `version` di `pubspec.yaml` dan `appVersion` di `lib/reader.dart`.
2. Android: `flutter build apk --release`. Butuh `android/key.properties` dan `android/nasehatku-release.jks`, yang **tidak** disimpan di repo.
3. Web: `flutter build web --release` lalu `firebase deploy --only hosting --project nasehatku`.
4. Aturan database: `firebase deploy --only firestore:rules --project nasehatku`.

## Mendaftarkan mubaligh

Buat dokumen `mubaligh/{uid}` lewat Firebase Console. UID tampil di aplikasi saat akun yang belum terdaftar masuk.
