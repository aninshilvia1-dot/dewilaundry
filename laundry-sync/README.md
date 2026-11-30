# DEWI LAUNDRY - website operasional

Aplikasi kasir dan Owner yang responsif untuk HP dan komputer. Data order, pembayaran, dan biaya tersimpan di Supabase. Perubahan data masuk ke perangkat lain secara realtime saat sedang online.

## Status project

Database Supabase yang diberikan sudah disiapkan: tabel aplikasi, aturan akses per peran/cabang, nomor nota, audit log, tutup kas, Realtime, bucket privat foto bukti QRIS, dan skema tambahan Owner. Website lokal juga sudah diisi Project URL dan publishable key yang diberikan. File ini belum dipublikasikan ke alamat internet; `file:///.../index.html` hanya bisa dibuka di komputer asal.

## Login User ID dan password

Layar login menerima username dan password. Username dipetakan ke alias internal Supabase berbentuk `<username>@login.dewilaundry.invalid`. Ikuti [panduan login username](USERNAME_LOGIN.md). Akun lama tetap dapat memakai email lama.

## Agar bisa dipakai login

1. Di Supabase, buka **Authentication > Users**, lalu buat akun aplikasi untuk Owner dan tiap kasir sesuai [panduan login User ID](USERID_LOGIN.md). Password dibuat dan disimpan langsung di Supabase, jangan dikirim lewat chat.
2. Ambil UUID masing-masing akun dari daftar Users, lalu masukkan profil melalui SQL Editor. Contoh:

   ```sql
   insert into public.profiles (id, full_name, role, branch_id, branch_name)
   values ('UUID_OWNER', 'Nama Owner', 'owner', null, 'Semua cabang');

   insert into public.profiles (id, full_name, role, branch_id, branch_name)
   values ('UUID_KASIR', 'Nama Kasir', 'staff', 'spi', 'Cabang SPI');
   ```

   Pastikan `branch_id` kasir sama dengan ID cabangnya. Owner memilih cabang dari daftar; kasir mengikuti cabang pada profil dan tidak bisa mengubahnya.
3. Setelah aplikasi nanti dipublikasikan, buka alamat publiknya di HP dan komputer, lalu masuk dengan akun yang sama project-nya. Fitur kamera bukti QRIS memerlukan alamat HTTPS.

## Perubahan pada revisi ini

- Ikon memakai SVG konsisten; nama aplikasi disesuaikan menjadi DEWI LAUNDRY.
- Jenis layanan dipilih dari daftar. CK-3 Days dan JS-3 Days berharga Rp4.000/kg; CK/JS 2 Days Rp5.000/kg; CK/JS 1 Day Rp6.000/kg. Daftar CKS Reguler Rp6.000/kg, Express Rp7.000/kg, Kilat Rp9.000/kg. Harga hanya bisa diubah untuk jenis Custom.
- Kategori order mencakup Kiloan, Karpet, Kasur, dan Wenter. Kategori selain Kiloan memakai layanan Custom sampai harga khususnya ditentukan.
- Saat membuat order, kasir meninjau total lebih dulu, lalu memilih status pembayaran, metode Tunai/QRIS, dan nominal. Kembalian dihitung otomatis. Untuk QRIS, foto bukti dapat diambil atau dipilih secara opsional dan disimpan privat di Supabase.
- Nota bisa dicetak. Saat status diubah menjadi Siap diambil, aplikasi menawarkan berbagi pesan beserta nota melalui menu berbagi HP. Pilihan ini meminta kasir memilih WhatsApp dan pelanggan. Chat langsung ke nomor tersimpan juga tersedia, dengan pesan yang sudah terisi; lampiran nota harus dikirim terpisah karena tautan chat WhatsApp tidak dapat melampirkan file. Jam operasional pada pesan saat ini 07.00â€“20.00 WIB.
- Tombol Selesai aktif setelah Siap diambil. Jika tagihan belum lunas, tombol itu meminta pelunasan dan metode pembayaran sebelum menandai cucian diserahkan.
- Biaya kategori Lainnya meminta keterangan. Pilihan Peruntukan dihapus.

## Harga dan revisi

Perubahan data operasional tersinkron otomatis. Perubahan tampilan atau fitur perlu dipublikasikan ulang. Untuk hosting tanpa Git, unggah kembali paket website; jika ingin setiap revisi kode terbit otomatis, sambungkan ke repository Git.

Paket website hanya memuat `index.html`, `app.js`, dan `styles.css`. `setup.sql` dan `migration-revisions.sql` tidak perlu ikut diunggah sebagai website. `migration-revisions.sql` sudah dijalankan pada project Supabase yang disiapkan. `migration-owner.sql` sudah dijalankan di Supabase agar modul Owner aktif. HPP dibatasi hanya untuk Owner; Supabase menghitung dan menyimpan HPP order baru tanpa menampilkannya ke kasir. Kasir hanya menerima daftar nama layanan dan harga. File `setup.sql` gabungan sudah memuat kedua bagian migrasi tersebut untuk pemasangan baru.

## Catatan

- Publishable key memang dipakai di browser; jangan pernah menggantinya dengan `service_role` key.
- Nomor nota dan keamanan akses bergantung pada fungsi/policy di Supabase yang sudah dipasang.
- WhatsApp meminta pengguna mengonfirmasi pesan/file sebelum dikirim.

## Revisi Owner terbaru

- Owner tidak melihat tombol Order baru. Ringkasan usaha ganda dan tautan Daftar Order di menu Owner dihapus; menu Pengaturan juga dihapus.
- Dashboard Owner menampilkan uang tunai, QRIS, dan transfer yang diterima. Laba rugi hanya berisi komponen laba rugi.
- Grafik penjualan dan pengeluaran menyediakan tampilan harian, mingguan, dan bulanan serta filter cabang. Laba rugi dan arus kas dapat difilter per cabang dan periode hari, minggu, bulan, atau tahun.
- Cabang dapat ditambah, diubah, dan dinonaktifkan; tabel karyawan ditampilkan di bawah cabang masing-masing. Cabang dinonaktifkan (bukan dihapus permanen) supaya riwayat nota lama tetap terjaga. Akun karyawan dibuat di Supabase Authentication.
- Biaya tetap dan variabel berada dalam satu halaman Biaya. Kontrol Owner hanya menampilkan pengajuan void dan log aktivitas, bukan seluruh nota.
- Metode Transfer tersedia saat pembayaran order dan pelunasan supaya penerimaan transfer tercatat pada dashboard dan arus kas.

## Revisi tampilan dan cabang

- Grafik Owner kini menyediakan tren harian, mingguan, bulanan, dan tahunan (lima tahun terakhir) dengan filter cabang.
- Karyawan dapat menambahkan biaya harian dari menu Biaya Harian.
- Owner dapat menambah dan mengubah cabang. Tombol Hapus cabang menonaktifkan cabang dan akun kerjanya setelah konfirmasi; data nota terdahulu tetap tersedia. Cabang nonaktif dapat diaktifkan kembali.
- Logo dari pengguna ditambahkan. Tema antarmuka memakai biru tua, toska, dan kuning dengan animasi ringan yang mengikuti pengaturan reduced motion perangkat.
