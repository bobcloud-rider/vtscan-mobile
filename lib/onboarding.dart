import 'package:flutter/material.dart';
import 'theme_util.dart';

// ============================================================
// Onboarding - popup informasi untuk user
// 1. showFirstTimeInfoPopup - popup info akun/data/user (Tombol Terima / Tidak)
// 2. showTabInfoPopup - popup penjelasan per tab (5 popup berbeda)
// Kedua popup pakai sistem PAGER (beberapa halaman + tombol kiri/kanan)
// supaya semua informasi muat tanpa bottom overflow.
// ============================================================

// ------------------------------------------------------------
// Popup info akun/data/user - muncul setelah tekan "Login dengan Google"
// untuk pertama kalinya. Tombol: Terima -> masuk app; Tidak -> tetap di login.
// ------------------------------------------------------------
Future<bool?> showFirstTimeInfoPopup(BuildContext context) {
  final sections = [
    _infoSection(
      title: 'Akun',
      desc:
          'Akun Google Anda digunakan hanya untuk masuk ke aplikasi ini. Akun tidak dihubungkan dengan data scan, tidak digunakan untuk iklan, dan tidak dibagikan ke pihak lain. Anda dapat keluar (logout) kapan saja dari tab Account — setelah logout, akun tidak lagi terkait dengan penggunaan app ini.',
    ),
    const SizedBox(height: 14),
    _infoSection(
      title: 'Data Scan',
      desc:
          'Saat Anda me-scan file atau folder, aplikasi menghitung hash SHA-256 file secara lokal, lalu hanya hash tersebut yang dikirim ke VirusTotal untuk diperiksa. Isi file tidak pernah di-upload — tidak ada data file yang meninggalkan perangkat Anda. Proses scan sepenuhnya READ-ONLY, tidak ada penghapusan atau karantina file.',
    ),
    const SizedBox(height: 14),
    _infoSection(
      title: 'Data Penggunaan',
      desc:
          'Untuk menampilkan statistik, aplikasi menyimpan data penggunaan di Firestore: jumlah scan, waktu penggunaan, dan perkiraan kuota. Data ini hanya metadata penggunaan — bukan isi file dan bukan data pribadi file Anda.',
    ),
    const SizedBox(height: 14),
    _infoSection(
      title: 'Informasi User',
      desc:
          'Informasi yang kami miliki tentang Anda hanyalah identitas akun Google yang digunakan untuk login dan metadata penggunaan di atas. Tidak ada akses ke file, folder, atau konten lain di perangkat Anda. Anda dapat melihat statistik penggunaan di tab Account, dan menghapus akun dari aplikasi kapan saja dengan logout.',
    ),
  ];
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder:
        (BuildContext context) => _PagedGuideDialog(
          title: 'Informasi Akun & Data',
          items: sections,
          chunkSize: 2, // 2 section per halaman
          showAcceptButtons: true, // tombol Tidak / Terima
          acceptValue: true,
        ),
  );
}

// ------------------------------------------------------------
// Popup penjelasan per tab - setiap tab punya popup masing-masing.
// Dipanggil dari tombol info (icon i) di AppBar (popup tab yang sedang aktif),
// dan muncul otomatis sekali saat pertama login (tab Scan).
// ------------------------------------------------------------
Future<void> showTabInfoPopup(BuildContext context, int tabIndex) {
  final nFeat = _tabFeatures(tabIndex).length;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder:
        (BuildContext context) => _PagedGuideDialog(
          title: _tabTitle(tabIndex),
          intro: _tabDesc(tabIndex),
          items: _tabFeatures(tabIndex),
          // halaman seimbang: fitur dibagi rata, umumnya hanya 1-2 halaman
          chunkSize: (nFeat / 2).ceil().clamp(1, 4),
        ),
  );
}

String _tabTitle(int tab) {
  switch (tab) {
    case 0:
      return 'Tab Scan';
    case 1:
      return 'Tab Results';
    case 2:
      return 'Tab Guard';
    case 3:
      return 'Tab Files';
    case 4:
      return 'Tab Account';
    default:
      return 'Panduan Tab';
  }
}

String _tabDesc(int tab) {
  switch (tab) {
    case 0:
      return 'Di tab ini Anda dapat memulai scan file atau folder. Pilih file/folder melalui Browse Storage, lalu tekan Scan. Aplikasi menghitung SHA-256 setiap file secara lokal dan mengirimnya ke VirusTotal untuk diperiksa (membutuhkan API Key). Hasil scan akan muncul di tab Results. PENTING: jika API Key belum dipasang, SEMUA hasil hanya hash + heuristik lokal dan ditandai "BELUM DIPERIKSA" — bukan clean. Pasang API Key di Tab Account terlebih dahulu.';
    case 1:
      return 'Di tab ini Anda melihat hasil scan terakhir. Setiap file menampilkan status pemeriksaan dari VirusTotal beserta detail lengkapnya. Tap sebuah item untuk melihat detail lengkap file dan membuka laporan di VirusTotal.';
    case 2:
      return 'Guard adalah fitur pemantauan otomatis terhadap penyimpanan selama aplikasi berjalan — file baru yang muncul di-hash dan diperiksa di VirusTotal secara otomatis. Kedua mode memantau SELURUH storage internal + SD card: folder populer (Download, WhatsApp, Telegram) dicek cepat tiap 5 detik, dan seluruh storage dipindai bergilir secara recursive — file baru di folder dalam terdeteksi dalam beberapa menit. Catatan: pemantauan hanya jalan selama aplikasi terbuka; saat ditutup, pemantauan berhenti — setelah buka lagi, tekan Periksa Sekarang. Guard juga dapat memeriksa link (URL) untuk melihat apakah situs mengandung file berbahaya.';
    case 3:
      return 'Di tab ini Anda menjelajahi seluruh penyimpanan seperti file manager. Anda dapat masuk ke folder, melihat file, membuat folder baru, dan menghapus file/folder.';
    case 4:
      return 'Di tab ini Anda mengelola akun dan pengaturan aplikasi: akun Google, API key VirusTotal (+ tombol link ke halaman Login & API Key VirusTotal di browser), kuota penggunaan, statistik penggunaan, dan logout.';
    default:
      return '';
  }
}

List<Widget> _tabFeatures(int tab) {
  switch (tab) {
    case 0:
      return [
        _featureItem(
          icon: Icons.folder_open_rounded,
          color: AppPalette.accent,
          title: 'Browse Storage',
          desc:
              'Membuka file manager untuk memilih folder atau file dari seluruh penyimpanan (internal + SD card).',
        ),
        _featureItem(
          icon: Icons.key_off_rounded,
          color: AppPalette.bad,
          title: 'Peringatan API Key',
          desc:
              'Jika API Key belum dipasang, semua hasil scan ditandai "BELUM DIPERIKSA" (peringatan kuning) — bukan clean. Pasang API Key di Tab Account, lalu scan ulang.',
        ),
        _featureItem(
          icon: Icons.search_rounded,
          color: AppPalette.info,
          title: 'Scan',
          desc:
              'Menghitung SHA-256 setiap file dan mengirimnya ke VirusTotal. Hasilnya muncul di tab Results.',
        ),
        _featureItem(
          icon: Icons.credit_card_rounded,
          color: AppPalette.purple,
          title: 'Status API Key & Kuota',
          desc:
              'Menampilkan status API Key (terpasang / belum di-set) dan sisa kuota hari ini. Jika kuota habis, sisa file disimpan dan dilanjutkan besok tanpa ulang hash.',
        ),
        _featureItem(
          icon: Icons.timer_rounded,
          color: AppPalette.bad,
          title: 'Rate Limiter',
          desc:
              'Aplikasi membatasi request ke VirusTotal (interval 15 detik) agar tidak melebihi batas API.',
        ),
      ];
    case 1:
      return [
        _featureItem(
          icon: Icons.list_alt_rounded,
          color: AppPalette.good,
          title: 'Daftar Hasil Scan',
          desc:
              'Menampilkan semua file yang sudah di-scan di sesi ini, lengkap dengan status hasil pemeriksaan.',
        ),
        _featureItem(
          icon: Icons.shield_rounded,
          color: AppPalette.accent,
          title: 'Status Hasil',
          desc:
              'Hasil pemeriksaan: Clean (aman), Malicious (bahaya — terdeteksi engine), Unrated (belum terdaftar di VirusTotal), atau BELUM DIPERIKSA (peringatan kuning — API Key belum dipasang, pasang dulu di Tab Account).',
        ),
        _featureItem(
          icon: Icons.sort_rounded,
          color: AppPalette.purple,
          title: 'Urutkan & Filter',
          desc:
              'Urutkan hasil berdasarkan Skor, Nama, Ukuran, Deteksi VT, Keputusan, atau Terbaru. Filter "hanya berbahaya" juga tersedia.',
        ),
        _featureItem(
          icon: Icons.details_rounded,
          color: AppPalette.info,
          title: 'Detail Scan',
          desc:
              'Tap item untuk melihat detail: jumlah engine (X/Y), entropy, SHA-256, dan ringkasan hasil.',
        ),
        _featureItem(
          icon: Icons.open_in_new_rounded,
          color: AppPalette.good,
          title: 'Buka di VirusTotal',
          desc:
              'Tombol untuk membuka laporan lengkap file langsung di website VirusTotal.',
        ),
        _featureItem(
          icon: Icons.delete_sweep_rounded,
          color: AppPalette.bad,
          title: 'Hapus Hasil',
          desc: 'Mengosongkan daftar hasil scan untuk memulai sesi scan baru.',
        ),
      ];
    case 2:
      return [
        _featureItem(
          icon: Icons.shield_rounded,
          color: AppPalette.warn,
          title: 'Aktifkan / Nonaktifkan Guard',
          desc:
              'Switch untuk mengaktifkan pemantauan otomatis. Saat aktif: file baru yang muncul selama aplikasi berjalan langsung di-hash dan diperiksa. Pemantauan berhenti saat aplikasi ditutup.',
        ),
        _featureItem(
          icon: Icons.storage_rounded,
          color: AppPalette.accent,
          title: 'Cakupan Pemantauan',
          desc:
              'SELURUH storage internal + SD card: folder populer (Download, WhatsApp, Telegram) dicek tiap 5 detik; semua folder dipindai bergilir secara recursive (file di folder dalam terdeteksi dalam beberapa menit).',
        ),
        _featureItem(
          icon: Icons.link_rounded,
          color: AppPalette.info,
          title: 'Scan Link (URL)',
          desc:
              'Memeriksa link/URL sebelum Anda download file dari situs tersebut. Jika API Key belum dipasang, hasil URL juga ditandai BELUM DIPERIKSA (bukan aman).',
        ),
        _featureItem(
          icon: Icons.refresh_rounded,
          color: AppPalette.good,
          title: 'Periksa Sekarang',
          desc:
              'Memeriksa manual file baru di penyimpanan — berguna setelah membuka aplikasi kembali.',
        ),
        _featureItem(
          icon: Icons.restart_alt_rounded,
          color: AppPalette.bad,
          title: 'Reset Known',
          desc:
              'Menghapus daftar file yang sudah ditandai (known files) agar di-scan ulang saat Guard aktif.',
        ),
        _featureItem(
          icon: Icons.history_rounded,
          color: AppPalette.purple,
          title: 'Hasil Auto-Scan',
          desc:
              'Daftar file yang ditemukan dan di-scan otomatis oleh Guard. Dapat dibersihkan kapan saja.',
        ),
        _featureItem(
          icon: Icons.notifications_rounded,
          color: AppPalette.warn,
          title: 'Notifikasi Ancaman',
          desc:
              'Notifikasi muncul saat Guard menemukan file baru yang mencurigakan (selama aplikasi berjalan), dengan tombol detail / buka di VirusTotal.',
        ),
      ];
    case 3:
      return [
        _featureItem(
          icon: Icons.folder_open_rounded,
          color: AppPalette.purple,
          title: 'Jelajahi Penyimpanan',
          desc:
              'File manager untuk navigasi masuk/keluar folder di seluruh penyimpanan (internal + SD card).',
        ),
        _featureItem(
          icon: Icons.create_rounded,
          color: AppPalette.accent,
          title: 'Buat Folder Baru',
          desc: 'Membuat folder baru di penyimpanan dari dalam aplikasi.',
        ),
        _featureItem(
          icon: Icons.delete_outline_rounded,
          color: AppPalette.bad,
          title: 'Hapus File / Folder',
          desc:
              'Menghapus file atau folder dari penyimpanan (dengan konfirmasi).',
        ),
      ];

    case 4:
      return [
        _featureItem(
          icon: Icons.lock_person_rounded,
          color: AppPalette.accent,
          title: 'Akun Google',
          desc:
              'Menampilkan email akun Google yang sedang masuk, serta tombol logout untuk keluar.',
        ),
        _featureItem(
          icon: Icons.key_rounded,
          color: AppPalette.info,
          title: 'API Key VirusTotal',
          desc:
              'Mengatur/mengganti API key VirusTotal. Key harus 64 karakter heksadesimal (0-9, a-f).',
        ),
        _featureItem(
          icon: Icons.sync_alt_rounded,
          color: AppPalette.good,
          title: 'Refresh Quota',
          desc:
              'Menyegarkan kuota penggunaan VirusTotal hari ini — memperbarui sisa request.',
        ),
        _featureItem(
          icon: Icons.bar_chart_rounded,
          color: AppPalette.purple,
          title: 'Statistik Penggunaan',
          desc:
              'Melihat statistik penggunaan aplikasi (jumlah scan, dll) yang disimpan di Firestore.',
        ),
        _featureItem(
          icon: Icons.open_in_new_rounded,
          color: AppPalette.good,
          title: 'Link VirusTotal',
          desc:
              'Tombol cepat untuk membuka halaman Login VirusTotal dan halaman API Key di browser.',
        ),
      ];

    default:
      return [];
  }
}

Widget _infoSection({required String title, required String desc}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: AppPalette.accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Text(desc, style: TextStyle(fontSize: 12)),
    ],
  );
}

Widget _featureItem({
  required IconData icon,
  required Color color,
  required String title,
  required String desc,
}) {
  return Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: color),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Text(desc, style: TextStyle(fontSize: 12)),
          ],
        ),
      ),
    ],
  );
}

// ============================================================
// Pager Dialog - popup multi halaman dengan tombol kiri/kanan
// Setiap halaman menampilkan sebagian item; tidak ada overflow.
// ============================================================
class _PagedGuideDialog extends StatefulWidget {
  final String title;
  final String? intro;
  final List<Widget> items;
  final int chunkSize;
  final bool showAcceptButtons;
  final bool acceptValue;

  const _PagedGuideDialog({
    required this.title,
    this.intro,
    required this.items,
    required this.chunkSize,
    this.showAcceptButtons = false,
    this.acceptValue = false,
  });

  @override
  State<_PagedGuideDialog> createState() => _PagedGuideDialogState();
}

class _PagedGuideDialogState extends State<_PagedGuideDialog> {
  int _page = 0;
  late final List<List<Widget>> _pages;

  @override
  void initState() {
    super.initState();
    _pages = _chunk(widget.items, widget.chunkSize);
    if (_pages.isEmpty) _pages.add([const SizedBox(height: 20)]);
  }

  List<List<Widget>> _chunk(List<Widget> items, int size) {
    final out = <List<Widget>>[];
    for (var i = 0; i < items.length; i += size) {
      out.add(
        items.sublist(i, (i + size) > items.length ? items.length : i + size),
      );
    }
    return out;
  }

  void _next() {
    if (_page < _pages.length - 1) {
      setState(() => _page++);
    } else {
      Navigator.pop(context);
    }
  }

  void _prev() {
    if (_page > 0) setState(() => _page--);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isFirst = _page == 0;
    final isLast = _page == _pages.length - 1;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.82,
        ),
        child: Container(
          width: double.maxFinite,
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // header: judul + tombol X
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.pop(context),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // content: halaman saat ini (scrollable untuk aman)
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // intro hanya di halaman pertama
                      if (_page == 0 && widget.intro != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            widget.intro!,
                            style: TextStyle(
                              fontSize: 13,
                              color: scheme.onSurfaceVariant,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ..._pages[_page],
                    ],
                  ),
                ),
              ),
              // footer: tombol navigasi (tab) / tombol Tidak+Terima (login)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Row(
                  children:
                      widget.showAcceptButtons
                          ? [
                            // navigasi icon di pojok kiri
                            IconButton(
                              icon: Icon(
                                Icons.chevron_left_rounded,
                                color:
                                    isFirst
                                        ? scheme.onSurfaceVariant
                                        : AppPalette.accent,
                              ),
                              onPressed: isFirst ? null : _prev,
                              visualDensity: VisualDensity.compact,
                            ),
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  side: BorderSide(color: scheme.outline),
                                ),
                                onPressed:
                                    () => Navigator.pop(
                                      context,
                                      !widget.acceptValue,
                                    ),
                                child: const Text('Tidak'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Center(
                              child: Text(
                                '${_page + 1} / ${_pages.length}',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppPalette.accent,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                ),
                                onPressed:
                                    () => Navigator.pop(
                                      context,
                                      widget.acceptValue,
                                    ),
                                child: const Text(
                                  'Terima',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            // navigasi icon di pojok kanan
                            IconButton(
                              icon: Icon(
                                Icons.chevron_right_rounded,
                                color:
                                    isLast
                                        ? scheme.onSurfaceVariant
                                        : AppPalette.accent,
                              ),
                              onPressed: isLast ? null : _next,
                              visualDensity: VisualDensity.compact,
                            ),
                          ]
                          : [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  side: BorderSide(color: scheme.outline),
                                ),
                                onPressed: isFirst ? null : _prev,
                                child: const Text('Kembali'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Center(
                                child: Text(
                                  '${_page + 1} / ${_pages.length}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppPalette.accent,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                ),
                                onPressed: _next,
                                child: Text(isLast ? 'Selesai' : 'Berikutnya'),
                              ),
                            ),
                          ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
