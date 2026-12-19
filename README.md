# Kadvra v1.0

Pemutar musik Android pribadi berbasis Flutter dengan antarmuka minimalis bertema gelap (*dark mode* + palet warna dinamis dari *cover art*). Seluruh pemrosesan berjalan langsung di perangkat (*on-device*) tanpa *backend* maupun biaya langganan (**Rp 0**).

## Fitur & Modul

1. **Core Audio Engine & Android System Integration**
   - Navigasi 3 tab (**Home**, **Search**, **Library**), *persistent mini-player*, dan layar *Now Playing* responsif.
   - `just_audio` + `audio_service` berjalan sebagai Android *Foreground Service* (`mediaPlayback`) dengan kontrol notifikasi, *lockscreen*, headset Bluetooth, dan *gapless playback*.
   - Antrean putar (*drag-to-reorder*), *shuffle*, dan *repeat* (`off`, `all`, `one`).
2. **Smart Metadata & Just-in-Time Stream Resolver**
   - Katalog pencarian, *artwork* 600×600, dan durasi referensi dari **iTunes Search API**.
   - Ekstraksi *stream* *just-in-time* lewat `youtube_explode_dart` tanpa menyimpan URL kedaluwarsa ke SQLite.
   - Pencocokan selisih durasi `< 7 detik`, prioritas *Official Audio / Topic*, dan *fallback* otomatis ke daftar *instance* publik **Piped API** yang dapat diatur dari menu Pengaturan.
3. **Multi-Version Audio Switcher & Real-Time DSP**
   - Panel **Versions** di layar *Now Playing* (Studio, Live, Acoustic, Remix/Cover).
   - Kontrol **Tempo** (`0.75x`–`1.50x`, kelipatan `0.05x`) dan **Pitch** (`-6` hingga `+6` semitone) secara *real-time* beserta tombol *Reset* satu ketukan.
4. **Open Offline Storage (Non-DRM) & Smart Auto-Cache LRU**
   - **Unduh Permanen** ke folder publik `Music/Kadvra/` dalam format `.m4a`/`.opus` lengkap dengan *embedded metadata* (judul, artis, album, *cover art*) via MediaStore API Android.
   - **Smart Auto-Cache** otomatis mengunduh lagu ke *cache* internal setelah diputar lebih dari 2 kali (`play_count > 2`).
   - *Eviction* **LRU** menjaga kuota (`500 MB`, `1 GB`, `2 GB`, `5 GB`) dan **tidak pernah** menghapus lagu unduhan permanen.
5. **Bilingual Synced Lyrics & A–B Section Loop**
   - Lirik tersinkronisasi dari **LRCLIB** berdasarkan judul, artis, dan durasi.
   - Deteksi bahasa lewat `google_mlkit_language_id` dan terjemahan bahasa Indonesia *on-device* lewat `google_mlkit_translation` (dengan dialog konfirmasi unduhan model `~30 MB` saat pertama kali digunakan) serta *cache* SQLite.
   - Kontrol **Loop A–B** (`Set A`, `Set B`, `Clear Loop`).
6. **Cross-Platform Playlist Importer**
   - Impor dari URL *playlist* publik YouTube atau daftar teks `"Judul - Artis"` per baris secara asinkron (*rate limit* `~400 ms`/item), lengkap dengan progres *real-time* dan ringkasan berhasil/gagal.

## Arsitektur & Skema Database (`drift`)

Arsitektur mengikuti lapisan **Data → Domain → UI (MVVM)**:
- `tracks`: `id`, `itunes_id`, `title`, `artist`, `album`, `duration_ms`, `artwork_url`, `resolved_source_id`, `play_count`, `last_played_at`, `local_file_path`, `is_permanent_download`, `cache_size_bytes`.
- `playlists` & `playlist_tracks`: relasi *many-to-many* berurutan dengan kolom `position`.
- `lyrics_cache`: `track_id`, `original_lrc`, `translated_lrc`, `source_lang`.
- `app_config`: daftar *instance* Piped API, *User-Agent* kustom, dan kuota *Smart Auto-Cache*.

## Pengembangan Lokal

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart analyze
flutter test
```

## Build APK Android (GitHub Actions)

Setiap `git push` ke branch `main` otomatis menjalankan workflow `.github/workflows/android-build.yml`:
1. `flutter pub get` & `build_runner`
2. `dart analyze` & `flutter test`
3. `flutter build apk --release`
4. Mengunggah artefak **`kadvra-v1.0-apk`** yang dapat diunduh langsung dari tab **Actions** repository GitHub.

## Konfigurasi Android

- `minSdk`: `24`, `targetSdk`: `35`, `compileSdk`: `35`
- Izin: `INTERNET`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `WAKE_LOCK`, `POST_NOTIFICATIONS`, `WRITE_EXTERNAL_STORAGE` (`maxSdkVersion="28"`).
