# TirtaGas (`umkm-depot-galon-lpg`)

Aplikasi mobile Flutter untuk pencatatan operasional depot air minum isi ulang (RO/Mineral 19L) dan pangkalan gas LPG (`3 kg`, `5.5 kg`, `12 kg`). TirtaGas berjalan offline-first memakai append-only Write-Ahead Log (`NdjsonWalRepository`) berantai hash SHA-256 dan menyertakan konfigurasi Firebase Local Emulator untuk sinkronisasi multi-perangkat.

## Masalah yang Diselesaikan

- **Pelacakan aset wadah berputar**: menjaga jumlah `isiDiGudang + kosongDiGudang + muatanKurirIsi + muatanKurirKosong + dipinjamPelanggan` tetap sama dengan `totalOwnedAssets` untuk setiap jenis galon dan tabung.
- **Rekonsiliasi manifest kurir**: memblokir penutupan shift (`TUTUP_SHIFT`) jika jumlah fisik wadah kembali atau total uang setoran (`Tunai`, `QRIS`, `Transfer`) berbeda dari catatan perjalanan.
- **Kontrol piutang dan titipan warung**: membatasi transaksi `PIUTANG` dan `PINJAM_WADAH` sesuai limit kredit masing-masing pelanggan, serta menyiapkan teks pengingat tagihan siap tempel ke WhatsApp.
- **Jejak audit anti-ubah**: setiap perubahan stok, harga, dan kas dicatat sebagai event terurut di `tirtagas.wal.ndjson` dengan rantai hash SHA-256 (`verifyWalIntegrity()`).

## Desain Sistem & Mockup (FigCraft)

File desain asli tersimpan di [docs/design/design.figcraft](docs/design/design.figcraft).

### Arsitektur & Model Database 3 Level
![Arsitektur dan ERD TirtaGas](docs/design/01-arsitektur-erd.png)

### Design System (Light & Dark Mode)
![Design System TirtaGas](docs/design/02-design-system.png)

### Alur UX & Layar Mobile (390dp)
![Mockup 4 Layar TirtaGas](docs/design/03-screens.png)

## Arsitektur & Teknologi

- **UI**: Flutter `3.44.4` + Material 3 (Light mode siang & Dark mode rekap malam, kontras WCAG AA `>= 4.5:1`, target sentuh `>= 48dp`, adaptif portrait/lanskap).
- **Domain & Kripto Lokal (`lib/domain/`)**: pure Dart tanpa paket eksternal, mencakup `LedgerProjector`, `WalHashChain` (SHA-256), `PinCrypto` (PBKDF2-HMAC-SHA256 10.000 iterasi + `constantTimeEquals` + rate-limit 5 kali salah), dan `WhatsappFormatter`.
- **Penyimpanan Lokal (`lib/data/`)**: `NdjsonWalRepository` menulis event append-only ke `tirtagas.wal.ndjson`, antrean sinkronisasi ke `tirtagas.outbox.ndjson`, dan snapshot pemulihan atomik ke `tirtagas.checkpoint.json`.
- **Blueprint Cloud (`firebase.json`, `firestore.rules`, `firestore.indexes.json`)**: aturan keamanan multi-tenant `ADMIN` vs `KURIR` dan konfigurasi Firebase Auth + Firestore Local Emulator.

## Menjalankan Proyek Secara Lokal

1. Pastikan Flutter SDK (`Dart >= 3.12.1`) terpasang.
2. Siapkan dependensi offline (`_templates/mobile-flutter-starter` sudah membawa `.pub-cache` lokal) atau jalankan `flutter pub get` bila terhubung ke internet:
   ```powershell
   $env:APPDATA = $env:TEMP
   $env:LOCALAPPDATA = $env:TEMP
   $env:PUB_CACHE = "$PWD\.pub-cache"
   dart --suppress-analytics analyze
   flutter test --no-pub --suppress-analytics
   ```
3. Jalankan aplikasi ke emulator Android, perangkat USB, atau desktop Windows:
   ```powershell
   flutter run
   ```
   PIN Admin awal pada data demo adalah `281126` (bisa langsung diubah dari tab **Admin > Ganti PIN**).

## Menjalankan Firebase Local Emulator (Opsional)

1. Salin berkas contoh environment:
   ```powershell
   Copy-Item .env.example .env
   ```
2. Jalankan emulator Auth (`9099`), Firestore (`8080`), dan Emulator UI (`4000`) menggunakan Firebase CLI:
   ```powershell
   firebase emulators:start
   ```

## Hasil Pengujian

- `dart --suppress-analytics analyze`: `No issues found!`
- `flutter test --no-pub --suppress-analytics`: `17/17` lulus, mencakup integritas rantai SHA-256 WAL, hukum kekekalan wadah, konkurensi mutasi, gerbang tutup shift, pedoman aksesibilitas Android/WCAG (`Light` & `Dark`), skala teks `1.6x`, dan layar lanskap `667x375`.
