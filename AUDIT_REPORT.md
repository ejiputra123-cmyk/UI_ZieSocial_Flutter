# Laporan Audit Kode — ZieSocial

> **Tanggal Audit:** 10 Desember 2026  
> **Lingkup:** Aplikasi Flutter (`flutter/ziesocial`) & Backend PHP/MySQL (`api/`, `config/`, `init_db.php`)

**Apa yang dilakukan repo ini:**  
ZieSocial adalah aplikasi media sosial Flutter (feed foto, like, komentar, follow, profil, DM teks/foto/voice note + typing indicator + push notification FCM) yang terhubung ke REST API PHP + MySQL di XAMPP dan Pusher Channels. Audit ini mengasumsikan beban **multi-user skala kecil–menengah** (puluhan hingga ratusan pengguna aktif bersamaan via server/ngrok).

---

## Ringkasan Prioritas

| Prioritas        | Jumlah Temuan | Sudah Diperbaiki | Belum Diperbaiki | Fokus Utama                                                                                                                                      |
| ---------------- | ------------: | ---------------: | ---------------: | ------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Must Fix**     |             9 |                3 |                6 | IDOR / tanpa autentikasi server, secret & channel publik Pusher, SSL disabled, kebocoran email/error DB, upload rentan, FCM sinkron, DDL runtime |
| **Should Fix**   |             7 |                3 |                4 | UI buntu & data dummy, URL ngrok hardcode, inkonsistensi HTML-encoding, duplikasi helper & minim test backend                                    |
| **Nice to Have** |             2 |                0 |                2 | Widget mati tidak terpakai, duplikasi token warna Design System                                                                                  |

---

## Must Fix (Kritis — Keamanan, Bug Nyata, & Risiko Skala)

### 1. ✅ [Selesai] File kunci Firebase Admin SDK salah nama & terbuka di webroot — seluruh FCM gagal diam-diam + risiko bocor

- **Lokasi:** [`config/FcmHelper.php#L17-L20`](../../config/FcmHelper.php#L17-L20), [`.gitignore#L1-L3`](../../.gitignore#L1-L3)
- **Apa ini:** `FcmHelper.php` memuat kredensial service account Firebase untuk mengirim push notification.
- **Masalah:** File yang ada bernama `config/ziesocial-6e1ac-firebase-adminsdk-fbsvc-ad02425f75.json`, sedangkan kode mencari `config/firebase-service-account.json`. Selain membuat **100% notifikasi FCM gagal diam-diam**, file kunci ini tidak ter-ignore oleh `.gitignore` dan berada di dalam `htdocs/ziesocial/config/` **tanpa `.htaccess`** sehingga berisiko terunduh lewat HTTP/ngrok atau ter-commit ke Git.
- **Perbaikan:** Pindahkan file ke luar `htdocs` (atau rename + buat `config/.htaccess` berisi `Require all denied`), tambahkan `config/*.json` ke `.gitignore`, lalu **rotate/revoke** key tersebut di Firebase Console jika pernah terekspos.
- **Jika diabaikan:** Notifikasi FCM tidak pernah terkirim, dan siapa pun yang mendapat file kunci bisa mengirim push notification atas nama aplikasi.

### 2. ✅ [Selesai] Tidak ada autentikasi server-side — seluruh API rentan IDOR (akses & ubah data user lain)

- **Lokasi:** [`api/auth/login.php#L36-L49`](../../api/auth/login.php#L36-L49), [`api/messages/read.php#L15-L33`](../../api/messages/read.php#L15-L33), [`api/posts/delete.php#L16-L42`](../../api/posts/delete.php#L16-L42), [`api/profile/update.php#L14-L18`](../../api/profile/update.php#L14-L18)
- **Apa ini:** Semua endpoint API memverifikasi identitas hanya dari angka `user_id`/`sender_id` yang dikirim klien.
- **Masalah:** Karena tidak ada token/session (JWT atau random bearer token), siapa pun cukup mengganti `user_id=2` pada request untuk membaca seluruh DM user lain, menghapus/mengedit postingan orang lain, mengubah profil orang lain, atau menimpa `fcm_token` akun lain.
- **Perbaikan:** Kembalikan token acak/JWT saat login & register, kirim di header `Authorization: Bearer <token>`, lalu ambil `$currentUserId` dari validasi token di server — bukan dari input klien.
- **Jika diabaikan:** Setiap akun, postingan, dan DM di database bisa dibaca dan dimodifikasi oleh siapa saja yang tahu URL server.

### 3. Secret Pusher di-hardcode di PHP & channel DM bersifat publik (bisa disadap)

- **Lokasi:** [`api/messages/create.php#L226-L230`](../../api/messages/create.php#L226-L230), [`api/messages/typing.php#L68-L72`](../../api/messages/typing.php#L68-L72), [`lib/viewmodel/chat_viewmodel.dart#L60-L72`](lib/viewmodel/chat_viewmodel.dart#L60-L72)
- **Apa ini:** Integrasi real-time chat dan indikator mengetik memakai Pusher Channels.
- **Masalah:** `appSecret` tertulis langsung di kode PHP, dan klien subscribe ke channel publik `chat-{userId}` tanpa autentikasi channel. Siapa pun dengan `apiKey` (yang memang ada di aplikasi) bisa subscribe ke `chat-1`, `chat-2`, dst. dan membaca pesan masuk orang lain secara real-time.
- **Perbaikan:** Pindahkan kredensial Pusher ke config privat/env, rotasi `appSecret`, dan ganti ke `private-chat-{userId}` dengan endpoint otorisasi Pusher yang memeriksa token user.
- **Jika diabaikan:** Semua DM real-time dapat diintip tanpa login.

### 4. Verifikasi SSL dimatikan di seluruh panggilan cURL keluar

- **Lokasi:** [`config/FcmHelper.php#L81-L82`](../../config/FcmHelper.php#L81-L82), [`config/FcmHelper.php#L172-L173`](../../config/FcmHelper.php#L172-L173), [`api/messages/create.php#L45-L46`](../../api/messages/create.php#L45-L46), [`api/messages/typing.php#L43-L44`](../../api/messages/typing.php#L43-L44)
- **Apa ini:** Request server-to-server PHP ke Google OAuth2, FCM, dan Pusher.
- **Masalah:** `CURLOPT_SSL_VERIFYPEER => false` dan `CURLOPT_SSL_VERIFYHOST => 0` mematikan pemeriksaan sertifikat HTTPS.
- **Perbaikan:** Konfigurasikan `curl.cainfo` (`cacert.pem`) di `php.ini` XAMPP, lalu hapus kedua opsi tersebut dari kode PHP.
- **Jika diabaikan:** Koneksi ke Google & Pusher rentan penyadapan _Man-in-the-Middle_ (MITM) sehingga token OAuth2 dan isi pesan bisa dicuri.

### 5. Kebocoran data email publik, error DB mentah, & `init_db.php` terbuka di webroot

- **Lokasi:** [`api/users/read.php#L51-L62`](../../api/users/read.php#L51-L62), [`api/profile/read.php#L98-L109`](../../api/profile/read.php#L98-L109), [`config/Database.php#L16-L18`](../../config/Database.php#L16-L18), [`init_db.php#L1-L112`](../../init_db.php#L1-L112)
- **Apa ini:** Endpoint pembacaan user/profil dan skrip setup awal database.
- **Masalah:** (a) `users/read.php` dan `profile/read.php` mengekspos `email` semua user ke publik; (b) `init_db.php` bisa dijalankan siapa saja lewat browser; (c) `Database.php` memakai `echo "Connection error: ..."` (merusak JSON) dan semua `catch (PDOException)` mengirim `$e->getMessage()` ke klien.
- **Perbaikan:** Hapus `email` dari `users/read.php` dan tampilkan di `profile/read.php` hanya bila `$viewer_id === $user_id`; pindahkan `init_db.php` ke luar webroot; catat error DB ke `error_log()` saja.
- **Jika diabaikan:** Daftar email seluruh pengguna bisa dipanen bebas, dan struktur tabel/kolom bocor lewat pesan error SQL.

### 6. Upload media rentan: MIME `application/octet-stream` lolos di voice note, `uploads/` tanpa proteksi eksekusi, & file yatim

- **Lokasi:** [`api/messages/create.php#L155-L179`](../../api/messages/create.php#L155-L179), [`api/posts/create.php#L78-L99`](../../api/posts/create.php#L78-L99)
- **Apa ini:** Handler upload foto postingan, foto DM, dan voice note.
- **Masalah:** `messages/create.php` mengizinkan MIME `application/octet-stream` (file biner apa pun yang dinamai `.mp3`/`.wav` lolos), tidak ada `uploads/.htaccess` untuk mematikan eksekusi skrip, dan jika `INSERT` DB gagal di `posts/create.php` atau `messages/create.php`, file yang sudah di-upload tidak dihapus kembali.
- **Perbaikan:** Perketat MIME audio, tambah `uploads/.htaccess` (`php_flag engine off`), dan `@unlink` file baru di blok `catch`/gagal DB.
- **Jika diabaikan:** Storage dipenuhi file sampah saat error DB, dan server lebih rentan penyalahgunaan upload.

### 7. Notifikasi FCM ke followers berjalan sinkron satu per satu — memblokir upload post hingga puluhan detik

- **Lokasi:** [`config/FcmHelper.php#L254-L287`](../../config/FcmHelper.php#L254-L287), [`api/posts/create.php#L96-L108`](../../api/posts/create.php#L96-L108)
- **Apa ini:** Pengiriman push notification ke followers setiap kali user membuat postingan baru.
- **Masalah:** `sendFcmToFollowers` memanggil cURL secara berurutan hingga 50 follower (`timeout 3 detik × 50` = potensi 150 detik) **sebelum** PHP mengirim respons `201` ke Flutter.
- **Perbaikan:** Gunakan `sendFcmToTopic()` yang sudah ada di `FcmHelper.php` (subscribe ke topic `user_{id}` saat follow) atau kirim secara paralel (`curl_multi`) / antrean background.
- **Jika diabaikan:** Akun dengan banyak follower akan mengalami upload post yang sangat lambat, timeout, atau terposting ganda karena user mengetuk ulang.



DONE ### 8. ✅ [Selesai] Semua request HTTP di Flutter tidak memiliki `timeout`

- **Lokasi:** [`lib/core/network.dart#L29-L97`](lib/core/network.dart#L29-L97)
- **Apa ini:** `ApiClient` (`get`, `post`, `upload`, `uploadOptional`) yang dipakai seluruh ViewModel.
- **Masalah:** Tidak ada `.timeout(...)` pada `http.get`/`http.post`/`request.send()`. Jika tunnel ngrok macet atau koneksi menggantung, Future tidak pernah selesai.
- **Perbaikan:** Tambahkan `.timeout(const Duration(seconds: 15))` untuk JSON dan `Duration(seconds: 30)` untuk upload media, serta tangkap `TimeoutException`.
- **Jika diabaikan:** Tombol loading (`isLoading`/`isSending`) terkunci selamanya hingga user menutup paksa aplikasi.

### 9. Skema DDL (`CREATE TABLE` / `ALTER TABLE`) dijalankan di dalam endpoint API runtime

- **Lokasi:** [`api/messages/create.php#L183-L194`](../../api/messages/create.php#L183-L194), [`api/profile/read.php#L18-L28`](../../api/profile/read.php#L18-L28), [`api/follows/toggle.php#L29-L39`](../../api/follows/toggle.php#L29-L39), [`api/auth/update_fcm_token.php#L34-L37`](../../api/auth/update_fcm_token.php#L34-L37)
- **Apa ini:** Pengecekan/pembuatan tabel dan kolom di setiap request masuk.
- **Masalah:** Menjalankan `CREATE TABLE` atau 3× `SHOW COLUMNS` + `ALTER TABLE` di jalur request reguler memicu _metadata lock_ MySQL dan overhead konstan; di bawah akses bersamaan, `ALTER TABLE` dapat menyebabkan race condition/deadlock.
- **Perbaikan:** Pindahkan semua DDL ke skrip migrasi sekali jalan, lalu hapus dari endpoint runtime.
- **Jika diabaikan:** Request chat dan profil melambat dan berisiko error _duplicate column_ / lock saat trafik naik.

---

## Should Fix (Skalabilitas, Bug UX, & Duplikasi)



DONE ### 10. ✅ [Selesai] Polling setiap 3 detik di `ChatRoomView` mengambil seluruh riwayat chat tanpa batas meski Pusher aktif

- **Lokasi:** [`lib/view/chat_room_view.dart#L89-L102`](lib/view/chat_room_view.dart#L89-L102), [`api/messages/read.php#L27-L33`](../../api/messages/read.php#L27-L33)
- **Apa ini:** Sinkronisasi pesan di ruang DM.
- **Masalah:** Setiap 3 detik, klien menarik **seluruh** riwayat percakapan (tanpa `LIMIT`) dan mengeksekusi `UPDATE is_read = 1`. Pada 50 user aktif bersamaan, ini menghasilkan ~17 query penuh per detik bahkan saat tidak ada pesan baru.
- **Perbaikan:** Jadikan polling hanya sebagai fallback saat Pusher terputus (mis. tiap 20–30 detik) dan tambahkan pagination (`limit` + `before_id`).
- **Jika diabaikan:** Server XAMPP/MySQL cepat kewalahan dan kuota/baterai pengguna boros.



DONE ### 11. ✅ [Selesai] Feed & pencarian user memuat seluruh isi tabel tanpa pagination + 4 subquery per baris

- **Lokasi:** [`api/posts/read.php#L15-L26`](../../api/posts/read.php#L15-L26), [`api/users/read.php#L19-L35`](../../api/users/read.php#L19-L35)
- **Apa ini:** Daftar postingan Home dan daftar akun di tab Search.
- **Masalah:** Query tidak memakai `LIMIT`/`OFFSET` dan menjalankan 4 correlated subquery (`likes`, `comments`, `follows`) untuk setiap baris.
- **Perbaikan:** Tambahkan `page`/`limit` (mis. 20 data per batch) dengan _infinite scroll_ di Flutter dan pastikan index DB pada `(post_id, user_id)` & `(follower_id, following_id)`.
- **Jika diabaikan:** Saat postingan/user mencapai ribuan, waktu muat Home dan penggunaan RAM HP melonjak tajam.

### 12. ✅ [Selesai] Tidak ada persistensi sesi login — user dipaksa login ulang setiap buka aplikasi

- **Lokasi:** [`lib/viewmodel/login_viewmodel.dart#L13-L50`](lib/viewmodel/login_viewmodel.dart#L13-L50), [`lib/main.dart#L63`](lib/main.dart#L63)
- **Apa ini:** Penyimpanan status user yang sedang login.
- **Masalah:** `_user` hanya disimpan di memori RAM. Setiap aplikasi ditutup, sesi hilang; membuka aplikasi dari notifikasi FCM (_terminated state_) juga terhenti di layar Login dulu.
- **Perbaikan:** Simpan token/user ke storage lokal (`flutter_secure_storage` atau `shared_preferences`), lalu cek di `LaunchView` untuk langsung masuk ke `HomeView`.
- **Jika diabaikan:** Pengalaman harian sangat mengganggu dan deep-link notifikasi tidak mulus.

### 13. Tombol UI buntu (_dead controls_) & fitur palsu di layar utama

- **Lokasi:** [`lib/view/login_view.dart#L260`](lib/view/login_view.dart#L260), [`lib/view/login_view.dart#L355-L367`](lib/view/login_view.dart#L355-L367), [`lib/widget/post_card.dart#L491-L518`](lib/widget/post_card.dart#L491-L518), [`lib/widget/stories_section.dart#L26-L62`](lib/widget/stories_section.dart#L26-L62), [`lib/view/home_view.dart#L43-L44`](lib/view/home_view.dart#L43-L44)
- **Apa ini:** `Forgot password?`, `Continue with Google/Apple`, tombol `Share`, `Bookmark`, `StoriesSection`, dan `_brandLogoUrl`.
- **Masalah:** Empat tombol pertama memakai `onTap: () {}` (diam saja saat diketuk); `Bookmark` hanya berubah di RAM lalu hilang saat refresh; `StoriesSection` berisi 5 user dummy dengan URL gambar Google AIDA sementara yang bisa mati kapan saja (begitu juga `_brandLogoUrl` di `home_view.dart`).
- **Perbaikan:** Hapus tombol/bagian yang belum memiliki backend sampai siap dipakai, dan pindahkan logo brand ke `assets/` lokal.
- **Jika diabaikan:** Pengguna mengira aplikasi rusak dan gambar logo/story sewaktu-waktu menjadi _broken image_.

### 14. URL ngrok di-hardcode di kode aplikasi

- **Lokasi:** [`lib/core/constants.dart#L3-L5`](lib/core/constants.dart#L3-L5)
- **Apa ini:** Konfigurasi `ApiConstants.baseUrl`.
- **Masalah:** `https://giver-suds-identity.ngrok-free.dev/ziesocial` tertulis permanen; setiap ganti environment/domain harus mengedit kode sumber dan rebuild ulang.
- **Perbaikan:** Gunakan `String.fromEnvironment('API_BASE_URL', defaultValue: ...)` agar bisa disuntikkan saat build (`--dart-define`).
- **Jika diabaikan:** Risiko build produksi/demo mengarah ke tunnel yang mati atau salah server.

### 15. Inkonsistensi HTML-encoding di API JSON & kurangnya validasi tipe di beberapa endpoint lama

- **Lokasi:** [`api/posts/create.php#L15-L120`](../../api/posts/create.php#L15-L120), [`api/comments/update.php#L19-L48`](../../api/comments/update.php#L19-L48), [`api/likes/toggle.php#L18-L19`](../../api/likes/toggle.php#L18-L19)
- **Apa ini:** Sanitasi teks dan parameter pada endpoint PHP.
- **Masalah:** `htmlspecialchars()` disimpan ke DB, lalu `posts/create.php` dan `comments/update.php` mengembalikan teks ter-encode (`&amp;`, `&#039;`) ke Flutter; `login.php` meng-`htmlspecialchars` email sebelum pencarian; `likes/toggle.php` tidak meng-cast ID dengan `(int)`.
- **Perbaikan:** Simpan teks mentah yang sudah di-`trim` (PDO prepared statement sudah mencegah SQL injection, dan Flutter merender teks murni bukan HTML) serta cast semua ID dengan `(int)`.
- **Jika diabaikan:** Karakter seperti `&`, `'`, atau `"` tampil rusak (`&amp;`) setelah buat post atau edit komentar.

### 16. Duplikasi helper Pusher di 2 file PHP & minimnya test untuk backend + auth

- **Lokasi:** [`api/messages/create.php#L24-L50`](../../api/messages/create.php#L24-L50), [`api/messages/typing.php#L22-L48`](../../api/messages/typing.php#L22-L48)
- **Apa ini:** Logika REST trigger Pusher dan pengujian otomatis.
- **Masalah:** `triggerPusherRest` dan kredensial Pusher disalin persis di dua file; seluruh 11 file test hanya ada di sisi UI/model Flutter tanpa satu pun test otomatis untuk endpoint PHP (auth, ownership, delete, upload).
- **Perbaikan:** Gabungkan ke 1 file `config/PusherHelper.php` dan buat skrip smoke-test API untuk auth & ownership.
- **Jika diabaikan:** Perubahan kunci/cluster Pusher rawan lupa di salah satu file, dan regresi keamanan backend tidak terdeteksi.

---

## Nice to Have (Lean & Kebersihan Kode)

### 17. Widget mati tidak terpakai (`AppButton` & `AppTextField`)

- **Lokasi:** [`lib/widget/app_button.dart`](lib/widget/app_button.dart), [`lib/widget/app_text_field.dart`](lib/widget/app_text_field.dart)
- **Apa ini:** Dua widget lama peninggalan sebelum redesign form.
- **Masalah:** Tidak direferensikan di mana pun pada `lib/` maupun `test/`.
- **Perbaikan:** Hapus kedua file tersebut (-109 baris kode mati).
- **Jika diabaikan:** Memenuhi folder `lib/widget/` dengan komponen usang yang berbeda warna dari Design System baru.

### 18. Token warna Design System disalin ulang di banyak layar (dan tidak seragam di chat)

- **Lokasi:** [`lib/view/home_view.dart#L30-L41`](lib/view/home_view.dart#L30-L41), [`lib/view/login_view.dart#L26-L36`](lib/view/login_view.dart#L26-L36), [`lib/view/edit_profile_view.dart#L39-L52`](lib/view/edit_profile_view.dart#L39-L52), [`lib/view/chat_room_view.dart`](lib/view/chat_room_view.dart)
- **Apa ini:** Definisi konstanta warna seperti `_primary`, `_surface`, `_error`.
- **Masalah:** Didefinisikan ulang di tiap View; layar baru memakai `#4D3BCE` sedangkan `chat_room_view.dart` masih memakai `#4F46E5`.
- **Perbaikan:** Ekstrak ke satu file `lib/core/app_colors.dart` (atau baca dari `Theme.of(context).colorScheme`).
- **Jika diabaikan:** Warna brand makin tidak konsisten tiap kali menambah halaman baru.

---

## Ringkasan Akhir

- **Verdict:** **6 dari 18 temuan (#1, #2, #8, #10, #11, #12)** sudah diperbaiki. Fitur UI/UX Flutter sudah berkembang sangat bagus, tetapi **sisi keamanan & kesiapan produksi backend masih kritis** — perbaiki segera **#3 (secret & private channel Pusher), #4 (SSL), #5 (kebocoran email & `init_db.php`), dan #6 (upload MIME & proteksi `uploads/`)** sebelum dipakai di luar lingkungan demo lokal.
- **Lean:** Minimal **-109 baris kode mati** (`AppButton`, `AppTextField`) + **~60 baris duplikasi** (`triggerPusherRest` & konstanta warna) bisa langsung dipangkas.
- **Not checked:** Eksekusi `flutter analyze` dan `flutter test` sempat berjalan lambat dan dibatalkan sebelum keluar hasil akhirnya; beberapa layar Flutter (`register_view.dart`, `inbox_view.dart`, `profile_view.dart`, `search_users_view.dart`, `comment_bottom_sheet.dart`, `launch_view.dart`) serta konfigurasi Gradle/iOS belum dibaca baris per baris.
