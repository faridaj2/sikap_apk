# Sikap Darsta

Aplikasi Android untuk SIKAP Darussalam 2. Dibuat dengan Flutter.
Aplikasi membuka web https://sikap.darussalam2.com di dalam WebView.

## Fitur

- Membuka halaman SIKAP di WebView (login, absen, absen siswa, laporan, dll).
- Meminta izin lokasi GPS dan memberi izin lokasi ke halaman web.
- Memblokir layar jika lokasi palsu (Fake GPS / mock location) terdeteksi.
  Layar terbuka lagi setelah lokasi asli terdeteksi.
- Tombol Back Android kembali ke halaman sebelumnya di web.

## Build APK di GitHub

1. Buat repository baru di GitHub, lalu push folder `sikap-app` ke branch `main`.
2. Buka tab **Actions** > **Build APK Sikap Darsta** > **Run workflow**.
3. Setelah selesai, unduh APK di bagian **Artifacts**: `sikap-darsta-apk`.
4. APK juga bisa diunduh di **Releases** jika workflow dijalankan dari GitHub Release.

Workflow berjalan otomatis setiap push ke `main`.

### Tanda tangan rilis (opsional)

Tanpa secret, APK ditandatangani dengan debug key dan tetap bisa diinstal.
Untuk tanda tangan rilis, tambahkan secret di **Settings > Secrets and variables > Actions**:

| Secret | Isi |
|---|---|
| `KEYSTORE_BASE64` | File keystore `.jks` yang diubah ke base64 |
| `KEYSTORE_PASSWORD` | Password keystore |
| `KEY_ALIAS` | Nama alias key |
| `KEY_PASSWORD` | Password key |

## Build lokal

```sh
flutter pub get
flutter build apk --release
```

APK ada di `build/app/outputs/flutter-apk/app-release.apk`.

## Catatan batas deteksi lokasi palsu

Deteksi memakai tanda lokasi palsu dari Android (`Location.isMock` /
`isFromMockProvider`) dan stream GPS Flutter (`Position.isMocked`).
Aplikasi Fake GPS biasa terdeteksi. Lokasi palsu lewat root atau modul Xposed
tingkat lanjut tidak selalu terdeteksi dari dalam aplikasi.
