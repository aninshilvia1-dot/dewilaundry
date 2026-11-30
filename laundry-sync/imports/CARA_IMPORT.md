# Panduan impor data awal SPI

Pada screenshot, tabel laundry_records menunjukkan 813 baris, jadi order tampaknya sudah masuk. Jangan impor ulang order_spi.csv agar tidak menggandakan order.

## Lanjutkan biaya variabel
1. Pada panel impor yang sedang terbuka, klik **Cancel**.
2. Di tabel **laundry_records**, pilih **Insert** → **Import data from CSV**.
3. Unggah [biaya_variabel_spi_koreksi.csv](./biaya_variabel_spi_koreksi.csv). Versi ini mengisi kolom angka kosong dengan 0 agar valid untuk tipe numeric.
4. Pastikan pratinjau menunjukkan 31 baris, lalu klik **Import data**.

## Biaya tetap
Impor [biaya_tetap_spi.csv](./biaya_tetap_spi.csv) ke tabel **laundry_fixed_costs** dengan cara yang sama. Pastikan pratinjau menunjukkan 5 baris.

Semua CSV ini untuk cabang SPI. Order mengikuti persetujuan: lunas dengan metode pembayaran tidak tercatat di sumber. Tanggal Agustus yang dikoreksi mengikuti persetujuan sebelumnya. Jangan impor ulang order jika 813 baris yang terlihat memang data order awal SPI.