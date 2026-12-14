# Laporan Audit Sistem Notifikasi (Android) — ZieSocial Flutter

- **Tanggal Audit**: 14 Desember 2026
- **Target Platform**: Android
- **Ruang Lingkup**: Konfigurasi Android & Gradle, FCM (`firebase_messaging: ^17.1.0`), Local Notifications (`flutter_local_notifications: ^23.0.3`), Realtime (`pusher_channels_flutter: ^2.2.0`), Manajemen Token & Sesi User, serta Routing & Payload Handling (`NotificationRouter`).

---

## 1. Ringkasan Kondisi Saat Ini

### Yang Sudah Baik
- **Konfigurasi Gradle & Desugaring**: `android/app/build.gradle.kts` (baris 11–18, 54) sudah menggunakan `compileSdk = 37`, Java 17, `isCoreLibraryDesugaringEnabled = true`, dan `com.android.tools:desugar_jdk_libs:2.1.4` sesuai kebutuhan `flutter_local_notifications: ^23.0.3`.
- **Google Services & Kecocokan `applicationId`**: Plugin `com.google.gms.google-services` (`4.4.2`) terpasang di `android/settings.gradle.kts` (baris 24) dan `android/app/build.gradle.kts` (baris 6). Nilai `applicationId = "com.example.ziesocial"` cocok dengan `package_name` pada `android/app/google-services.json` (baris 12).
- **Manifest Dasar & Launch Mode**: Permission `POST_NOTIFICATIONS`, meta-data `com.google.firebase.messaging.default_notification_channel_id` (`ziesocial_high_importance`), dan `android:launchMode="singleTop"` sudah terpasang di `android/app/src/main/AndroidManifest.xml` (baris 3–19).
- **Background Handler**: `firebaseMessagingBackgroundHandler` di `lib/core/notifications_service.dart` (baris 13–23) sudah berupa top-level function dengan anotasi `@pragma('vm:entry-point')` dan mengecek `Firebase.apps.isEmpty` sebelum memanggil `Firebase.initializeApp()`.
- **Tidak Ada Duplikasi Notifikasi Pusher vs FCM**: `lib/viewmodel/chat_viewmodel.dart` (baris 142–205) hanya memperbarui state UI/room/inbox dari event `pusher_channels_flutter` tanpa memicu local notification, sehingga tidak bertabrakan dengan FCM.
- **Keamanan Parsing Payload**: `NotificationPayload.fromMap` di `lib/core/notification_router.dart` (baris 30–71) aman terhadap `null`, key hilang, dan perbedaan tipe `int`/`String`, serta sudah dilengkapi unit test di `test/notification_router_test.dart`.

### Ringkasan Temuan

| Tingkat Keparahan | Jumlah | Ringkasan |
| --- | :---: | --- |
| **Critical** | 3 | Cold-start race condition (`LaunchView` menimpa route notifikasi), ketidakcocokan API token `register()`/`onRegistered` (FID vs FCM token) & risiko gagal re-emit saat ganti akun, token tidak dibersihkan pada forced logout 401 & tidak ada revokasi lokal saat logout offline. |
| **High** | 4 | Tap local notification saat terminated tidak ditangani (`getNotificationAppLaunchDetails`), double permission prompt Android 13+ & blocking listener di `initialize()`, risiko R8 resource shrinking menghapus icon notifikasi (`keep.xml`), small icon memakai `@mipmap/ic_launcher` (tampil kotak putih). |
| **Medium** | 5 | `syncTokenToServer()` dipanggil berulang di `_loadPosts()`, permission `USE_FULL_SCREEN_INTENT` tidak terpakai (risiko penolakan Play Store), stacking `ChatRoomView` & rusaknya foreground suppression, tap notifikasi aktivitas tidak pindah tab ke Home Feed, `_localNotifications.show()` tanpa `try/catch` & stream listener tidak disimpan. |
| **Low** | 3 | Fallback channel tipe `unknown` masuk ke `_activityChannel`, background handler tidak menampilkan data-only payload, detail urutan `configureApiClient` / guard `Firebase.apps` / AGP `9.1.0` vs `9.1.1` / `com.example.*`. |

---

## 2. Daftar Temuan

### Critical

#### [C-1] Race Condition Cold-Start: `LaunchView` Menimpa Halaman Tujuan Notifikasi (`pushReplacement`)
- **File & Baris**:
  - `lib/core/notification_router.dart` (baris 93–134)
  - `lib/view/launch_view.dart` (baris 92–130)
  - `lib/core/notifications_service.dart` (baris 159–162)
- **Penyebab & Skenario Kegagalan**:
  1. Saat aplikasi dalam kondisi **terminated** dan user sudah memiliki sesi tersimpan, user mengetuk notifikasi `chat` atau `follow`.
  2. `LaunchView.didChangeDependencies()` langsung menjalankan `restoreSession()` (~10 ms) sehingga `LoginViewModel.user` menjadi non-null, sementara `LaunchView` tetap aktif selama **1100 ms** menunggu animasi selesai.
  3. Di tengah animasi tersebut (misalnya pada t = 150 ms), `getInitialMessage()` selesai dan memanggil `NotificationRouter.handleRawPayload()`.
  4. `_isSessionReady(context)` hanya mengecek `context.read<LoginViewModel>().user != null`, bukan apakah `HomeView` sudah aktif. Akibatnya, `ChatRoomView` / `ProfileView` langsung di-`push` di atas `LaunchView`.
  5. Pada t = 1100 ms, animasi `LaunchView` selesai dan memanggil `Navigator.of(context).pushReplacement(HomeView)`. Di Flutter, `pushReplacement` mengganti **route teratas** (`ChatRoomView`/`ProfileView`) dengan `HomeView`. User langsung tertendang keluar dari halaman tujuan notifikasi dan `LaunchView` tertinggal di bawah `HomeView` pada back stack.
- **Rekomendasi Perbaikan**:
  Tambahkan flag eksplisit di `NotificationRouter` (misalnya `bool _isHomeReady = false;`) yang di-set `true` di `HomeView.initState()` dan `false` saat logout. Selama `!_isHomeReady`, semua payload dari `handleRawPayload()` wajib disimpan ke `_pendingPayload` dan baru dieksekusi oleh `consumePendingIfReady()` setelah `HomeView` ter-mount.

---

#### [C-2] Penggunaan API `register()`/`onRegistered` (Firebase Installation ID / FID) vs FCM Registration Token & Risiko Gagal Re-emit Saat Ganti Akun
- **File & Baris**:
  - `lib/core/notifications_service.dart` (baris 217–231)
  - `lib/core/constants.dart` (baris 22)
- **Penyebab & Skenario Kegagalan**:
  1. Pada `firebase_messaging: ^17.1.0`, `_messaging.register()` + `_messaging.onRegistered` menghasilkan **Firebase Installation ID (FID)** (string 22 karakter untuk skema direct-send baru), **bukan** FCM Registration Token klasik (`getToken()` / `onTokenRefresh`). Jika backend PHP (`api/auth/update_fcm_token.php` dan pengirim FCM HTTP v1) masih mengirim push dengan field `"token": "<fcm_token>"`, FCM akan menolak pengiriman dengan error `INVALID_ARGUMENT` / `UNREGISTERED` sehingga **seluruh notifikasi gagal terkirim**.
  2. Pada sisi native Android (`FlutterFirebaseRegisteredLiveData`), `onRegistered` hanya terpanggil saat `FirebaseMessagingService.onRegistered(fid)` dipicu. Jika perangkat sudah terdaftar lalu user berganti akun di perangkat yang sama, pemanggilan `register()` belum tentu memicu ulang `onRegistered`, sehingga akun baru tidak pernah mengirim token/ID ke server.
- **Rekomendasi Perbaikan**:
  - Pastikan format target yang digunakan backend PHP (FCM HTTP v1 `token` klasik atau FID direct-send).
  - Jika backend memakai FCM HTTP v1 `token` standar: gunakan `await _messaging.getToken()` untuk sinkronisasi awal secara deterministik dan dengarkan `_messaging.onTokenRefresh` untuk pembaruan token (meskipun bertanda `@Deprecated` di v17.1.0 selama backend belum bermigrasi ke FID).
  - Jika backend sudah mendukung FID: simpan FID terakhir yang diterima di memory/cache agar saat user berganti akun, FID tersebut tetap langsung disinkronkan ke backend tanpa bergantung pada event `onRegistered` ulang.

---

#### [C-3] Token FCM Tidak Dihapus pada Forced Logout (401 Unauthorized) & Tidak Ada Revokasi Lokal Saat Logout Offline
- **File & Baris**:
  - `lib/main.dart` (baris 49–68)
  - `lib/core/notifications_service.dart` (baris 234–248)
- **Penyebab & Skenario Kegagalan**:
  1. Pada callback `apiClient.onUnauthorized` di `lib/main.dart` (baris 53–58), `NotificationService.instance.clearTokenFromServer(...)` **tidak pernah dipanggil**. Akibatnya `_syncedUserId`, `_activeChatTargetId`, dan `_tokenRefreshSub` tetap aktif untuk akun lama meski user sudah diarahkan ke `LoginView`.
  2. Pada logout normal (`clearTokenFromServer`), kode hanya memanggil API `_sendToken(userId: targetUserId, token: '')` tanpa memanggil `_messaging.deleteToken()` / `_messaging.unregister()`. Jika perangkat offline atau request timeout saat logout, penghapusan di server gagal secara diam-diam dan token perangkat tetap valid di sisi Firebase.
  3. **Dampak**: Notifikasi pribadi (DM, like, komentar) milik **Akun A** tetap masuk ke perangkat setelah Akun A logout atau setelah **Akun B** login di perangkat yang sama.
- **Rekomendasi Perbaikan**:
  - Panggil pembersihan state dan revokasi lokal `NotificationService` di dalam `apiClient.onUnauthorized`.
  - Panggil `_messaging.deleteToken()` / `_messaging.unregister()` (dibungkus `try/catch`) pada `clearTokenFromServer()` agar token perangkat benar-benar dibatalkan di sisi FCM meskipun perangkat sedang offline saat logout.

---

### High

#### [H-1] Notifikasi Lokal yang Di-tap Saat Aplikasi Terminated Tidak Pernah Ditangani
- **File & Baris**:
  - `lib/core/notifications_service.dart` (baris 114–162)
- **Penyebab & Skenario Kegagalan**:
  - Notifikasi FCM saat **foreground** ditampilkan melalui `flutter_local_notifications`.
  - Jika user membiarkan notifikasi itu di tray, menutup/kill aplikasi (**terminated**), lalu mengetuk notifikasi lokal tersebut:
    - `FirebaseMessaging.instance.getInitialMessage()` mengembalikan `null` di Android (karena notifikasi bukan berasal dari system tray FCM).
    - `getNotificationAppLaunchDetails()` tidak pernah dicek, sehingga payload tap tidak pernah diteruskan ke `NotificationRouter`.
- **Rekomendasi Perbaikan**:
  Tambahkan pengecekan launch details setelah `_localNotifications.initialize(...)`:
  ```dart
  final launchDetails = await _localNotifications.getNotificationAppLaunchDetails();
  if (launchDetails?.didNotificationLaunchApp == true) {
    final payload = launchDetails?.notificationResponse?.payload;
    if (payload != null && payload.isNotEmpty) {
      try {
        final data = Map<String, dynamic>.from(jsonDecode(payload));
        onNotificationTap?.call(data);
      } catch (e) {
        debugPrint('Local launch payload parse error: $e');
      }
    }
  }
  ```

---

#### [H-2] Double Permission Prompt Android 13+ & `await requestPermission()` Memblokir Registrasi Listener
- **File & Baris**:
  - `lib/core/notifications_service.dart` (baris 85–166)
  - `lib/main.dart` (baris 33)
- **Penyebab & Skenario Kegagalan**:
  1. **Double Prompt**: Baris 91 memanggil `_messaging.requestPermission(...)` (yang di `firebase_messaging` 17.1.0 sudah memicu dialog runtime `POST_NOTIFICATIONS` di Android 13+) lalu baris 137 memanggil `androidPlugin?.requestNotificationsPermission()` lagi. Jika user menolak prompt pertama, prompt kedua langsung muncul saat itu juga; penolakan kedua menyebabkan Android 13+ memblokir izin secara permanen pada peluncuran pertama.
  2. **Blocking Listener**: Karena kedua permintaan izin di-`await` **sebelum** baris 147–162, registrasi `onMessage`, `onMessageOpenedApp`, dan `getInitialMessage()` tertahan selama dialog terbuka atau batal teregistrasi bila `requestPermission()` error karena `Activity` belum ter-attach saat dipanggil dari `main()` sebelum `runApp()`.
  3. **Permanent Dead State**: `_isInitialized = true` di-set pada baris 87 **sebelum** blok `try`. Jika terjadi error saat inisialisasi (misal Google Play Services bermasalah atau `Activity` belum siap), `initialize()` tidak akan pernah bisa di-retry sepanjang sesi aplikasi.
- **Rekomendasi Perbaikan**:
  - Gunakan hanya satu mekanisme request permission (hapus duplikasinya).
  - Pisahkan registrasi channel dan listener (`onMessage`, `onMessageOpenedApp`, `getInitialMessage`, `getNotificationAppLaunchDetails`) agar langsung berjalan tanpa menunggu dialog izin.
  - Pindahkan pemanggilan request runtime permission ke waktu setelah UI siap (misalnya di `HomeView` setelah login).
  - Set `_isInitialized = true` hanya di akhir blok `try` setelah inisialisasi berhasil, disertai `Completer`/lock untuk mencegah race condition pemanggilan paralel.

---

#### [H-3] R8 Resource Shrinking di Release Build Berpotensi Menghapus Icon Notifikasi (Tidak Ada `keep.xml`)
- **File & Baris**:
  - `android/app/build.gradle.kts` (baris 38)
  - `android/app/proguard-rules.pro` (baris 1–2)
  - `lib/core/notifications_service.dart` (baris 102, 195)
- **Penyebab & Skenario Kegagalan**:
  - `flutter_local_notifications` mereferensikan icon notifikasi melalui string dinamis dari Dart (`'@mipmap/ic_launcher'` atau `'@drawable/...'`).
  - Pada release build, R8 resource shrinking aktif secara default dan dapat menghapus resource yang tidak direferensikan secara statis di XML/Java/Kotlin. Tanpa `keep.xml`, notifikasi di release build dapat gagal tampil secara diam-diam atau melempar `PlatformException` (`invalid_icon`).
- **Rekomendasi Perbaikan**:
  Buat file `android/app/src/main/res/raw/keep.xml`:
  ```xml
  <?xml version="1.0" encoding="utf-8"?>
  <resources xmlns:tools="http://schemas.android.com/tools"
      tools:keep="@drawable/ic_stat_notification,@mipmap/ic_launcher" />
  ```
  *(Catatan: ProGuard rules untuk GSON pada `flutter_local_notifications` v23 sudah otomatis disertakan oleh plugin sejak v19+.)*

---

#### [H-4] Small Icon Notifikasi Menggunakan `@mipmap/ic_launcher` (Tampil Kotak/Bulatan Putih Polos di Android)
- **File & Baris**:
  - `lib/core/notifications_service.dart` (baris 101–103, 195)
  - `android/app/src/main/AndroidManifest.xml` (baris 13–16)
  - `android/app/src/main/res/` (tidak ada drawable monochrome notifikasi)
- **Penyebab & Skenario Kegagalan**:
  - Android 5.0+ (API 21+) mengabaikan seluruh warna RGB pada small notification icon dan hanya merender alpha channel-nya. Menggunakan `@mipmap/ic_launcher` (berwarna penuh) serta tidak mendeklarasikan `com.google.firebase.messaging.default_notification_icon` di `AndroidManifest.xml` menyebabkan small icon tampil sebagai **kotak/bulatan putih polos** di status bar.
- **Rekomendasi Perbaikan**:
  - Tambahkan vector drawable monochrome (putih dengan latar transparan), misalnya `android/app/src/main/res/drawable/ic_stat_notification.xml`.
  - Gunakan `@drawable/ic_stat_notification` di `AndroidInitializationSettings`, `AndroidNotificationDetails.icon`, dan tambahkan meta-data di `AndroidManifest.xml`:
    ```xml
    <meta-data
        android:name="com.google.firebase.messaging.default_notification_icon"
        android:resource="@drawable/ic_stat_notification" />
    <meta-data
        android:name="com.google.firebase.messaging.default_notification_color"
        android:resource="@color/notification_accent" />
    ```

---

### Medium

#### [M-1] `syncTokenToServer()` Dipanggil Berulang Kali di Dalam `_loadPosts()`
- **File & Baris**:
  - `lib/view/home_view.dart` (baris 74–84, 127, 525, 554, 650)
  - `lib/core/notifications_service.dart` (baris 217–231)
- **Penyebab & Skenario Kegagalan**:
  - `_loadPosts()` dipanggil setiap pull-to-refresh di Home Feed, pull-to-refresh di Activity Feed, klik "Coba Lagi", dan saat kembali dari `CreatePostView`.
  - Setiap panggilan membatalkan `_tokenRefreshSub`, membuat subscription baru, dan memanggil `_messaging.register()` tanpa concurrency lock, berpotensi memicu spam API `update_fcm_token.php` dan subscription leak jika dua pemanggilan bertumpuk.
- **Rekomendasi Perbaikan**:
  Pindahkan `syncTokenToServer(userId)` keluar dari `_loadPosts()` agar hanya dijalankan **sekali per sesi** (di `HomeView.initState()` atau saat login berhasil), dan tambahkan guard bila `_syncedUserId == userId` serta subscription sudah aktif.

---

#### [M-2] Permission `USE_FULL_SCREEN_INTENT` Tidak Terpakai di `AndroidManifest.xml`
- **File & Baris**:
  - `android/app/src/main/AndroidManifest.xml` (baris 7)
- **Penyebab & Skenario Kegagalan**:
  - Aplikasi tidak memiliki fitur alarm atau panggilan masuk full-screen, namun mendeklarasikan `USE_FULL_SCREEN_INTENT`. Sejak Android 14 (API 34), Google Play menerapkan pembatasan ketat terhadap permission ini dan dapat **menolak rilis aplikasi** saat review.
- **Rekomendasi Perbaikan**:
  Hapus `<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>` dari `AndroidManifest.xml`.

---

#### [M-3] Stacking `ChatRoomView` & Rusaknya Foreground Suppression Saat Berpindah Chat via Notifikasi
- **File & Baris**:
  - `lib/core/notification_router.dart` (baris 141–162)
  - `lib/view/chat_room_view.dart` (baris 62, 140)
- **Penyebab & Skenario Kegagalan**:
  1. Saat berada di `ChatRoomView(User A)` lalu mengetuk notifikasi dari **User B**, `ChatRoomView(User B)` di-`push` di atasnya. Ketika user menekan Back ke `ChatRoomView(User A)`, `ChatRoomView(User B).dispose()` memanggil `setActiveChatTarget(null)` dan `setActiveRoom(null)`, sehingga foreground suppression dan active room Pusher untuk User A ikut terhapus.
  2. Jika user mengetuk notifikasi dari **User A** saat `ChatRoomView(User A)` sudah terbuka, `navigator.push` tetap menumpuk instance `ChatRoomView(User A)` kedua.
- **Rekomendasi Perbaikan**:
  - Di `ChatRoomView.dispose()`, hanya clear jika target masih cocok (`if (NotificationService.instance.activeChatTargetId == widget.targetUserId) ...`) atau kelola active chat target dengan `RouteAware` / stack.
  - Di `NotificationRouter._navigate()`, hindari push `ChatRoomView` baru jika `activeChatTargetId == targetId`.

---

#### [M-4] Tap Notifikasi `new_post` / `like` / `comment` Tidak Memindahkan Tab `HomeView` & Mengabaikan `postId`
- **File & Baris**:
  - `lib/core/notification_router.dart` (baris 163–171)
  - `lib/view/home_view.dart` (baris 29, 766–774)
- **Penyebab & Skenario Kegagalan**:
  - `navigator.popUntil((route) => route.isFirst)` tidak mengubah `_currentIndex` pada `HomeView`. Jika user berada di tab Search/Reels/Profile, user tetap tertahan di tab tersebut dan tidak melihat feed yang di-refresh. Field `postId` juga belum digunakan.
- **Rekomendasi Perbaikan**:
  Tambahkan mekanisme untuk berpindah ke tab Home Feed (`_currentIndex = 0`) saat mengetuk notifikasi aktivitas, dan pertimbangkan navigasi/scroll ke `postId` terkait.

---

#### [M-5] `_localNotifications.show()` Tanpa `try/catch` & Stream Subscription Tidak Disimpan
- **File & Baris**:
  - `lib/core/notifications_service.dart` (baris 147–156, 207–213)
- **Penyebab & Skenario Kegagalan**:
  - `_localNotifications.show(...)` tidak dibungkus `try/catch` di dalam callback async `onMessage.listen`, sehingga `PlatformException` (misal izin ditolak atau icon gagal dimuat) menjadi unhandled async error.
  - `StreamSubscription` dari `FirebaseMessaging.onMessage` dan `FirebaseMessaging.onMessageOpenedApp` tidak disimpan; jika `initialize()` di-retry atau dipanggil ulang di pengujian, listener akan ter-register ganda.
- **Rekomendasi Perbaikan**:
  Bungkus `_localNotifications.show(...)` dengan `try/catch` serta simpan dan batalkan `_onMessageSub` & `_onMessageOpenedAppSub` sebelum mendaftarkan ulang.

---

### Low

#### [L-1] Channel `_defaultChannel` (`ziesocial_high_importance`) Tidak Digunakan di Foreground Fallback
- **File & Baris**: `lib/core/notifications_service.dart` (baris 60–68, 184–186)
- **Detail**: `_showForegroundNotification()` mengarahkan tipe `unknown` ke `_activityChannel`, padahal `_defaultChannel` sudah dibuat dan didaftarkan di `AndroidManifest.xml`. Arahkan tipe `unknown` ke `_defaultChannel` agar konsisten.

#### [L-2] Background Handler Tidak Menampilkan Notifikasi untuk Data-Only Payload
- **File & Baris**: `lib/core/notifications_service.dart` (baris 13–23)
- **Detail**: `firebaseMessagingBackgroundHandler` hanya mencatat log (`debugPrint`). Pastikan backend selalu mengirim payload `notification + data`, atau tambahkan pemanggilan `flutter_local_notifications` di background handler jika backend suatu saat mengirim data-only message.

#### [L-3] Detail Konfigurasi & Guard Minor
- **Urutan `configureApiClient`**: Di `lib/main.dart` (baris 33–39), panggil `NotificationService.instance.configureApiClient(apiClient)` **sebelum** `initialize()`.
- **Guard `Firebase.apps.isNotEmpty`**: Tambahkan pengecekan `if (Firebase.apps.isEmpty) return;` di `syncTokenToServer()` / `clearTokenFromServer()` agar aman bila `Firebase.initializeApp()` gagal di `main.dart`.
- **Versi AGP & `applicationId` Produksi**: `android/settings.gradle.kts` (baris 22) memakai AGP `9.1.0` (README `flutter_local_notifications` 23.0.3 menyarankan minimal `9.1.1`), dan `applicationId` masih `com.example.ziesocial` (harus diganti beserta `google-services.json` sebelum rilis ke Play Store).

---

## 3. Prioritas Perbaikan yang Disarankan

1. **Perbaiki Mekanisme Token FCM & Sesi Logout** (`[C-2]`, `[C-3]`, `[M-1]`):
   - Cocokkan API token (`getToken()`/`onTokenRefresh` vs `register()`/`onRegistered`) dengan backend PHP (`update_fcm_token.php` & pengirim FCM).
   - Bersihkan state dan lakukan revokasi lokal token pada logout normal maupun forced logout (`onUnauthorized`).
   - Pindahkan `syncTokenToServer()` keluar dari `_loadPosts()`.
2. **Perbaiki Cold-Start Race Condition & Terminated Local Notification** (`[C-1]`, `[H-1]`):
   - Tambahkan state `_isHomeReady` di `NotificationRouter` agar navigasi notifikasi tidak tertimpa `LaunchView.pushReplacement`.
   - Tambahkan pengecekan `getNotificationAppLaunchDetails()` untuk tap notifikasi lokal saat aplikasi terminated.
3. **Rapikan `initialize()`, Permission Android 13+, dan Error Handling** (`[H-2]`, `[M-5]`, `[L-1]`, `[L-3]`):
   - Hapus double permission prompt, pisahkan request permission dari registrasi listener, simpan `StreamSubscription`, bungkus `_localNotifications.show()` dalam `try/catch`, dan perbaiki penempatan `_isInitialized = true`.
4. **Siapkan Aset & Konfigurasi Release Android** (`[H-3]`, `[H-4]`, `[M-2]`):
   - Buat icon notifikasi monochrome (`@drawable/ic_stat_notification`), tambahkan `default_notification_icon` di `AndroidManifest.xml`, buat `android/app/src/main/res/raw/keep.xml`, dan hapus `USE_FULL_SCREEN_INTENT`.
5. **Poles UX Navigasi & Suppression** (`[M-3]`, `[M-4]`):
   - Cegah stacking duplicate `ChatRoomView`, jaga `activeChatTargetId` saat kembali dari chat lain, dan pindahkan tab `HomeView` ke Home Feed saat mengetuk notifikasi aktivitas.
