# VTScan Mobile 🛡️

**Deteksi file berbahaya di Android berbasis VirusTotal API**

| | |
|---|---|
| **Mahasiswa** | FAZA RIZAL ANNAFI |
| **NIM** | 2411100 |
| **Kelas** | IFB5A (Kelompok 1) |
| **Framework** | Flutter (Android) |
| **Backend** | Firebase (Auth + Firestore) |
| **Integrasi** | VirusTotal API v3 |

---

## 📱 Tentang Aplikasi

VTScan Mobile mendeteksi file berbahaya dengan menghitung **hash SHA-256 secara
lokal** di perangkat, lalu mengirim **hanya hash-nya** ke VirusTotal untuk
diperiksa oleh ±70 antivirus engine. **Isi file tidak pernah di-upload** —
aplikasi sepenuhnya READ-ONLY, tidak ada modifikasi/penghapusan file otomatis.

## ✨ Fitur

### 1. Scan File & Folder
- **Browse Storage** — pilih file/folder dari seluruh penyimpanan
- Hash SHA-256 lokal dengan progress per file (resume: hash tidak dihitung ulang)
- Heuristik lokal: deteksi tipe (PE/ZIP/Magic bytes), **entropy analysis**, double extension
- **Fusion verdict**: kombinasi hasil VT + heuristik → LIKELY CLEAN / UNRATED / SUSPICIOUS / MALICIOUS
- Tanpa API key → hasil ditandai **"BELUM DIPERIKSA"** (tidak ada hasil clean palsu)

### 2. Results
- Verdict + skor risiko + alasan per file (X/Y engine, entropy, SHA-256)
- Sort: Skor / Nama / Ukuran / **Deteksi VT** / **Keputusan** / **Terbaru**
- Detail lengkap + tombol **(i)** penjelasan semua istilah
- Buka laporan langsung di website VirusTotal

### 3. Guard (Real-time Protection)
- Memantau **SELURUH storage internal + SD card**:
  folder populer (Download, WhatsApp, Telegram) tiap 5 detik +
  **deep scan recursive bergilir** ke semua folder
- File baru otomatis di-hash & diperiksa + notifikasi
- **Scan URL sebelum download** via VirusTotal URL API
- Periksa Sekarang / Reset Known

### 4. Files
- File manager: jelajahi, cari, urutkan, buat folder, ganti nama, salin/pindah, hapus
- Long-press pilih → langsung scan

### 5. Account
- Login Google (Firebase Auth)
- API Key VirusTotal (disimpan lokal di HP, **tidak ikut di APK**)
- Link cepat: Login VirusTotal & Ambil API Key
- Kuota harian (free tier: 4 req/menit, 500/hari) + rate limiter
- Statistik penggunaan (Firestore) + halaman statistik

### Plus
- 🌗 Dark/Light mode (di AppBar setiap tab)
- 📖 Popup panduan per tab (tombol **i**) + first-time privacy notice

---

## 🔒 Privasi & Keamanan

- File **tidak pernah meninggalkan perangkat** — hanya hash SHA-256 yang dikirim ke VirusTotal
- API key **TIDAK ter-embed** di APK; setiap pengguna memasang API key gratis miliknya sendiri
  (ambil di [virustotal.com](https://www.virustotal.com/gui/my-apikey), 64 karakter heksadesimal)
- Data penggunaan: hanya metadata (login, tab, scan, guard) ke Firestore — bukan isi file

## 🛠️ Build

```bash
flutter pub get
flutter build apk --release
# hasil: build/app/outputs/flutter-apk/app-release.apk
```

## 📲 Install APK

1. Download APK → tap → izinkan "Install unknown apps" → Install
2. Kalau Play Protect minta konfirmasi → "Install anyway"
3. Login Google → pasang API Key VirusTotal gratis (tab Account → Ambil API Key)

## 🧪 Testing

File tes: [EICAR test file](https://en.wikipedia.org/wiki/EICAR_test_file) —
standar industri untuk uji antivirus, pasti terdeteksi MALICIOUS (±65/73 engine),
bukan malware sungguhan.

---

*Proyek tugas mata kuliah — dibuat dengan Flutter ❤️*
