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

## Mengisi dari file Word

Mubaligh bisa mengisi banyak nasehat sekaligus dari file Word (.docx) lewat Halaman mubaligh → Isi dari file Word. File dibaca di perangkat dan hasilnya selalu masuk sebagai draf.

Bagikan `templates/Template-NasehatKu.docx` ke mubaligh. Judul paling atas menjadi topik, setiap judul nasehat menjadi satu nasehat, dan setiap kotak dalil berisi teks Arab, artinya, dan riwayat. Di Word versi komputer, dalil dan nasehat ditambah dengan tombol + di pojok kanan bawah kotaknya. PDF tidak didukung karena teks Arabnya rusak saat diambil.

## Mendaftarkan mubaligh

Buat dokumen `mubaligh/{uid}` lewat Firebase Console. UID tampil di aplikasi saat akun yang belum terdaftar masuk.
