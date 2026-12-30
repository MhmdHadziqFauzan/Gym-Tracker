# Gym Tracker App: SPEC (v2: Flutter + Firebase + Rust core)

Dokumen ini untuk Claude Code. Baca seluruhnya sebelum menulis kode. Bangun per milestone (bagian 10), jalankan app setelah tiap milestone, dan jangan lanjut tanpa persetujuan.

Perubahan dari v1: framework diganti dari Expo ke **Flutter**, Firebase pindah dari Fase 2 ke **inti MVP**, dan logika domain (progresi, statistik, validasi backup) ditulis dalam **Rust**. Program latihan, katalog, dan fitur tidak berubah.

## 1. Tujuan

Aplikasi pribadi (1 pengguna) untuk:

- Melihat jadwal latihan hari ini.
- Mencatat set, beban, dan reps per gerakan.
- Timer rest otomatis.
- Mencatat treadmill dan berat badan.
- Melihat katalog alat gym (foto, kode, variasi gerakan).

Prioritas: cepat dipakai satu tangan di gym, **offline-first** (WiFi gym sering lemah). Bahasa UI: **Inggris** (sejak 2026-12-24, permintaan pemilik: "Bahasanya dominan bahasa inggris aja"; sebelumnya Indonesia). Satuan: kg, km, menit. Format angka Inggris (titik desimal, koma ribuan, misal `3.5`, `1,050`).

Tujuan kedua: **proyek portofolio**. Kode, arsitektur, tes, dan dokumentasi harus layak ditunjukkan ke perekrut (lihat bagian 9).

## 2. Keputusan teknis

| Hal | Pilihan |
| --- | --- |
| Framework UI | Flutter (Dart) |
| Platform target | **Android** dulu. iOS di luar cakupan MVP (butuh Mac untuk build) |
| Auth | Firebase Auth, Google Sign-In (+ Anonymous Auth untuk mode simulasi di build debug) |
| Database | Cloud Firestore dengan **cache offline persisten** (aktif default di Android/iOS) |
| Logika domain | Rust crate `gym_core`, dipanggil dari Dart lewat `flutter_rust_bridge` (v2) |
| State | Riverpod |
| Navigasi | go_router |
| Grafik | fl_chart |
| Notifikasi / timer | flutter_local_notifications |
| Katalog + ilustrasi | Dibundel sebagai asset (JSON + SVG ilustrasi per gerakan, foto asli sebagai cadangan), **tidak** di Firestore/Storage |
| Package id | `com.gymtracker` |
| Bahasa README / docs | Inggris (UI app juga Inggris sejak 2026-12-24) |
| Backup tambahan | Export/import file JSON (divalidasi oleh Rust) |

Catatan untuk Claude Code:

- **Jangan menebak versi.** Cek dokumentasi terbaru Flutter, FlutterFire, dan flutter_rust_bridge sebelum memasang package apa pun. Pakai `flutterfire configure` untuk konfigurasi Firebase, dan template resmi flutter_rust_bridge untuk integrasi Rust.
- Path proyek mengandung spasi (`_Manage Document`, `_Personal Project`). Di M0, verifikasi bahwa build Android + Rust (cargokit/NDK) berhasil di path ini. Jika gagal karena spasi, pindahkan repo ke path tanpa spasi (misal `D:\dev\gym_tracker`) dan laporkan.
- Konfigurasi Firebase (`google-services.json`, `firebase_options.dart`) bukan rahasia dan boleh masuk repo. Keamanan dijamin oleh Security Rules (bagian 5.3).

### 2.1 Pembagian tanggung jawab

| Lapisan | Isi | Aturan |
| --- | --- | --- |
| Flutter (Dart) | UI, navigasi, state, akses Firebase, notifikasi, baca asset | Tidak ada logika progresi atau statistik di Dart |
| Rust `gym_core` | Saran progresi, deload, kenaikan beban, rest default, statistik (beban maks, estimasi 1RM, volume mingguan), validasi + migrasi file backup | **Fungsi murni**: tanpa I/O, tanpa jaringan, tanpa Firebase, tanpa jam sistem (tanggal/minggu dikirim sebagai argumen). Semua diuji dengan `cargo test` |
| Firebase | Penyimpanan data pengguna, sinkron, auth | Firestore adalah sumber kebenaran untuk data pengguna |

### 2.2 Aturan offline (penting)

- Pengguna harus **login sekali saat online**. Setelah itu app harus bisa dipakai penuh tanpa internet.
- ID dokumen dibuat di klien (`collection.doc().id`), supaya bisa menulis saat offline.
- **Jangan `await` hasil tulis Firestore di alur UI.** Saat offline, Future dari `set()`/`update()` baru selesai setelah server menerima data, jadi UI bisa macet. Tulis secara fire-and-forget. UI membaca dari snapshot stream (cache lokal langsung ter-update).
- Tampilkan indikator sinkron kecil (dari `snapshot.metadata.hasPendingWrites`): "Tersimpan di HP" vs "Tersinkron".
- Katalog dan foto alat selalu dibaca dari asset, jadi tetap tampil walau belum login atau offline.

## 3. Program latihan (seed)

Frekuensi: Senin-Jumat. Treadmill setelah angkat beban. Sejak M3 (2026-12-24) nama hari di bawah hanya label `program_days`: pengguna memilih sendiri tipe hari (Push / Pull + varian A/B, Leg Day, Full Body) di beranda, dengan saran rotasi dari Rust `suggest_day` (bagian 6). Rest default: compound 90-120 dtk, isolasi 45-60 dtk, core 45 dtk.

### Senin: Full Body (seluruh tubuh kena, set ringan; boleh lebih dari 6 gerakan)

| Kode | Gerakan | Set x Rep | Rest |
| --- | --- | --- | --- |
| 064 | 45-Degree Leg Press | 2x12 | 90-120 dtk |
| 022 | Seated Chest Press | 2x12 | 90 dtk |
| 001 | Lat Pulldown | 2x12 | 90 dtk |
| 011 | Cable Lateral Raise (One Arm) | 2x15 | 45-60 dtk |
| 017 | Cable Curl (Straight Bar) | 2x12 | 45-60 dtk |
| 013 | Triceps Rope Pushdown | 2x12 | 45-60 dtk |
| 021 | Cable Crunch (Rope) | 3x12 | 45 dtk |

Diubah 2026-12-24 (review M4, pilihan pemilik): Full Body mengenai seluruh tubuh (kaki, dada, punggung, bahu, biceps, triceps, perut), Leg Curl pindah ke Leg Day.

Treadmill: `062` Easy Walk, 20 menit (kaki sudah lelah).

### Selasa: Push A

| Kode | Gerakan | Set x Rep | Rest |
| --- | --- | --- | --- |
| 025 | Incline Chest Press | 3x10 | 90-120 dtk |
| 028 | Shoulder Press | 3x10 | 90-120 dtk |
| 034 | Pec Fly | 3x12 | 45-60 dtk |
| 011 | Cable Lateral Raise (One Arm) | 3x12-15 | 45-60 dtk |
| 013 | Triceps Rope Pushdown | 3x12 | 45-60 dtk |

Treadmill: `061` Incline Walk, 30 menit.

### Rabu: Pull A

| Kode | Gerakan | Set x Rep | Rest |
| --- | --- | --- | --- |
| 031 | Seated Row | 3x10-12 | 90-120 dtk |
| 002 | Seated Lat Pulldown | 3x10-12 | 90-120 dtk |
| 071 | Seated Lat Pull | 3x10-12 | 90-120 dtk |
| 035 | Rear Delt Fly | 3x15 | 45-60 dtk |
| 009 | Face Pull (Rope) | 3x15 | 45-60 dtk |
| 037 | EZ Bar Preacher Curl | 3x10-12 | 45-60 dtk |

Treadmill: `061`, 30 menit.

### Kamis: Push B

| Kode | Gerakan | Set x Rep | Rest |
| --- | --- | --- | --- |
| 022 | Seated Chest Press | 3x10-12 | 90-120 dtk |
| 030 | Neutral-Grip Shoulder Press | 3x10 | 90-120 dtk |
| 044 | Incline Dumbbell Press | 3x10 | 90-120 dtk |
| 011 | Cable Lateral Raise (One Arm) | 3x12-15 | 45-60 dtk |
| 014 | Triceps Straight Bar Pushdown | 3x12 | 45-60 dtk |

Treadmill: `061`, 30 menit.

### Jumat: Pull B

| Kode | Gerakan | Set x Rep | Rest |
| --- | --- | --- | --- |
| 003 | Close-Grip Lat Pulldown | 3x10 | 90-120 dtk |
| 071 | Seated Lat Pull | 3x10-12 | 90-120 dtk |
| 007 | One-Arm Cable Row | 3x10 per side | 90-120 dtk |
| 035 | Rear Delt Fly | 3x15 | 45-60 dtk |
| 017 | Cable Curl (Straight Bar) | 3x10-12 | 45-60 dtk |
| 018 | Cable Hammer Curl (Rope) | 2x12 | 45-60 dtk |

Treadmill: `061`, 30 menit.

### Leg Day (tanpa hari tetap, ditambahkan 2026-12-24)

Pilihan pemilik (review M4): versi ringan 4 gerakan, karena kaki baru mulai dilatih. Leg Curl hanya di hari ini.

| Kode | Gerakan | Set x Rep | Rest |
| --- | --- | --- | --- |
| 064 | 45-Degree Leg Press | 3x12 | 90-120 dtk |
| 058 | Hack Squat | 2x10 | 90-120 dtk |
| 070 | Seated Leg Curl | 3x12 | 45-60 dtk |
| 068 | Leg Press Calf Raise | 2x15 | 45-60 dtk |

Treadmill: `062` Easy Walk, 15 menit (cooldown).

### Sabtu dan Minggu

- Sabtu: `061` Incline Walk 30-45 menit, opsional (boleh di-skip).
- Minggu: rest.

Untuk seed, rest berbentuk rentang disimpan sebagai **nilai atas** (90-120 → 120, 45-60 → 60). Pengguna bisa mengubahnya di Pengaturan.

### Setelan treadmill default

Incline 3, speed 3,5-4 km/jam. Aturan naik: ubah **satu hal saja per minggu** (durasi dulu, lalu incline, lalu speed), maksimal sekitar 10% per minggu.

### Aturan progresi (diimplementasikan di Rust, bagian 6)

- Double progression: jika semua set mencapai batas atas rentang reps dan masih tersisa 1-2 reps, naikkan beban sedikit di sesi berikutnya (mesin: 1 plat; plate-loaded: 2,5 kg per sisi; dumbbell: pasangan berikutnya).
- Deload: minggu ke-6, kurangi beban 10-20% atau kurangi 1 set per gerakan.
- Program harus **dapat diedit** (data-driven, bukan hardcode), supaya mudah diubah.

### Catatan rancangan program

- Rotasi saran (2026-12-24): Push → Pull → Leg Day → Full Body. Full Body memakai 2 set ringan per kelompok otot supaya tidak bertabrakan dengan hari Push/Pull/Leg berikutnya.
- Kaki kena 2x per siklus (Leg Day berat + Full Body ringan). Leg Day sengaja ringan di awal (4 gerakan, 2-3 set) karena kaki baru dimulai dan treadmill tiap hari sudah membebani kaki.
- Program bisa ditambah saat latihan lewat **"Tambah latihan"** (bagian 7), dan diedit permanen lewat Pengaturan (M5).

## 4. Katalog alat dan gerakan (seed)

Sumber asli: `_Source.Data/katalog_alat_gym.docx` dan `_Source.Data/foto_alat/`. Salin foto ke `assets/equipment/` (perkecil ke sisi terpanjang ±1280 px jika perlu). Kolom Catatan di bawah diambil dari docx, diterjemahkan ke bahasa Inggris (2026-12-24, app berbahasa Inggris).

Belum ada foto untuk barbell bebas dan leg extension. Alat-alat ini belum masuk katalog. Leg Curl (E16) masuk katalog 2026-12-24 dari gambar referensi pemilik (mesin selectorized TRUE).

### 4.0 Ilustrasi (2 jenis)

Ada **dua jenis gambar**. Keduanya ditampilkan di app (Hari Ini, Sesi Latihan, Katalog). Foto asli tetap bisa dibuka dengan tap, untuk mengenali alat di gym.

| Jenis | Jumlah | Sudut pandang | Isi | File |
| --- | --- | --- | --- | --- |
| **Gambar alat** | 16 (E01-E16) | **Tampak depan** (seperti stiker petunjuk di `034-036_Rear_Delt_Pec_Fly_2_stiker_petunjuk.jpg`) | Alat saja, **tanpa orang** | `assets/equipment_art/<ID>.svg` |
| **Gambar gerakan** | 70 (001-070) | Tampak samping, figur menghadap kanan | Mannequin sedang melakukan gerakan + alat, otot target disorot | `assets/exercises/<kode>.svg` |

Pengecualian: gerakan yang arahnya menyamping (lateral raise, pec fly, rear delt fly, dll.) boleh digambar tampak depan atau belakang supaya gerakannya terbaca.

Aturan bersama:

- Dibuat oleh generator di `tools/illustrations/` (Node). **Jangan digambar manual satu per satu.** Satu mannequin dengan kerangka sendi (pose + IK) dan komponen mesin yang dipakai ulang menjaga gaya tetap seragam.
- Geometri (`geom.mjs`, `figure.mjs`, `parts.mjs`, `scenes.mjs`) terpisah dari gaya gambar. Gaya gambar: **rounded** (kapsul, sudut membulat, highlight lembut) di `rounded.mjs`. Render dengan `node render.mjs [kode...]`.
- Output: `design/illustrations/svg/<kode atau ID>.svg`, disalin ke `assets/exercises/` (gerakan) dan `assets/equipment_art/` (alat). Preview PNG di `design/illustrations/preview/` (termasuk `sheet.png`).
- Kanvas 512x512, lantai di y≈440, latar transparan (latar gelap disediakan app). Skala alat harus sama di gambar alat dan gambar gerakan.
- Warna: rangka abu tua, aksen **lime `#C6E23A`** (warna alat di gym ini), mannequin abu terang, **otot target oranye `#FF6B3D`**, panah gerak lime putus-putus.
- Tanpa teks di dalam gambar. Kode dan nama gerakan ditampilkan oleh UI.
- Render di Flutter dengan `flutter_svg`.
- Status (2026-12-22): **semua 84 gambar sudah dibuat** (E01-E15 + 001-069). 2026-12-24: + E16 dan 070 (Leg Curl), total 86. Preview cepat: `design/illustrations/preview/sheet-equipment.png` dan `sheet-001-012.png` ... `sheet-061-070.png`.
- Variasi yang tidak bisa dibedakan dari pose saja ditandai dengan penanda kecil, bukan teks: inset lebar grip, inset jarak kaki, jam pasir untuk tempo lambat, dan ikon jenis jalan di treadmill (lihat `_Source.Data/Memory/03-illustrations.md`).

### 4.1 Alat

`load_type` menentukan cara menghitung kenaikan beban (bagian 6). Nilai `increment_kg` adalah default dan **harus bisa diedit di Pengaturan**, karena berat plat tiap mesin perlu dicek langsung di gym.

| ID | Alat | Kode gerakan | load_type | Foto |
| --- | --- | --- | --- | --- |
| E01 | Lat Pulldown (Selectorized) | 001-005, 071 | selectorized | `001-005_Lat_Pulldown.jpg` |
| E02 | Cable Station (Adjustable Pulley) | 006-021 | selectorized | `006-021_Cable_Station_1.jpg`, `_2.jpg` |
| E03 | Seated Chest Press / Chest Press Vertical (Selectorized) | 022-024 | selectorized | `022-024_Seated_Chest_Press_1.jpg`, `_2.jpg` |
| E04 | Incline Chest Press (Plate-Loaded) | 025-027 | plate_loaded | `025-027_Incline_Chest_Press_1.jpg`, `_2.jpg`, `_3.jpg` |
| E05 | Shoulder Press (Plate-Loaded) | 028-030 | plate_loaded | `028-030_Shoulder_Press_1.jpg`, `_2.jpg` |
| E06 | Seated Row (Plate-Loaded) | 031-033 | plate_loaded | `031-033_Seated_Row_Plate_Loaded.jpg` |
| E07 | Rear Delt / Pec Fly Machine (Selectorized) | 034-036 | selectorized | `034-036_Rear_Delt_Pec_Fly_1.jpg`, `_2_stiker_petunjuk.jpg` |
| E08 | Preacher Curl Bench + EZ Bar | 037-040 | plate_loaded (040: dumbbell) | `037-040_Preacher_Curl_EZ_Bar_1.jpg`, `_2.jpg` |
| E09 | Pulldown Machine (handles from above, pushed down; Push Day machine) | 041 | plate_loaded | `041_Pulldown_Machine_1.jpg`, `_2.jpg` |
| E10 | Standing Multi Flight Machine | 042 | selectorized | `042_Standing_Multi_Flight_Machine_1.jpg`, `_2.jpg` |
| E11 | Dumbbell Rack + Bench | 043-051 | dumbbell | `043-051_Dumbbell_Rack.jpg` |
| E12 | Smith Machine + Adjustable Bench | 052-057 | plate_loaded | `052-057_Smith_Machine_Bench.jpg` |
| E13 | Hack Squat (Plate-Loaded) | 058-060 | plate_loaded | `058-060_Hack_Squat.jpg` |
| E14 | Treadmill (DHZ) | 061-063 | cardio | `061-063_Treadmill.jpg` |
| E15 | Leg Press + Hack Squat (Plate-Loaded 2-in-1) | 064-069 | plate_loaded | `064-069_Leg_Press_Hack_Squat_2in1_gambar_referensi.jpg` (gambar referensi, bukan foto asli) |
| E16 | Seated Leg Curl (Selectorized) | 070 | selectorized | `070_Leg_Curl_gambar_referensi.png` (gambar referensi, bukan foto asli) |

Default kenaikan (bisa diedit):

- `selectorized`: 5 kg (1 plat stack, dikonfirmasi pemilik 2026-12-23). Bisa diatur per alat.
- `plate_loaded`: 2,5 kg per sisi = **5 kg total**. Plat yang tersedia di gym: 2,5 / 5 / 10 / 15 / 20 / 25 kg (simpan di `settings.plateSizesKg`, tampilkan sebagai bantuan "pasang plat apa"). Plat boleh dikombinasi (misal 5 + 2,5 = 7,5); tombol −/+ memakai langkah default, angka lain diketik sendiri.
- `dumbbell`: pasangan berikutnya dari daftar `dumbbell_weights_kg` di Pengaturan (default: 2,5, 5, 7,5, 10, 12,5, 15, 17,5, 20, 25, 30 kg; dikonfirmasi pemilik 2026-12-23, seed v2 + migrasi untuk user lama sejak M3, lihat 5.2).
- `cardio`: tidak ada kenaikan beban.

**Konvensi pencatatan beban** (wajib konsisten supaya grafik benar; tampilkan sebagai teks bantuan di layar sesi):

- Selectorized: angka yang tertera di stack.
- Plate-loaded / Smith / EZ bar: total plat yang dipasang di kedua sisi, **tanpa** berat mesin atau bar.
- Dumbbell: berat **satu** dumbbell.

### 4.2 Gerakan (kode = ID tetap, jangan diubah)

| Kode | Gerakan | Alat | Catatan |
| --- | --- | --- | --- |
| 001 | Lat Pulldown | E01 | Back (lats), wide grip |
| 002 | Seated Lat Pulldown | E01 | Seated, thighs held by the roller |
| 003 | Close-Grip Lat Pulldown | E01 | Narrow / neutral grip |
| 004 | Reverse-Grip Lat Pulldown | E01 | Underhand grip, biceps help |
| 005 | Single-Arm Lat Pulldown | E01 | One arm, focus on each side |
| 006 | Seated Cable Row (V-handle) | E02 | Mid back, low pulley |
| 007 | One-Arm Cable Row | E02 | Back, one arm |
| 008 | Straight-Arm Pulldown | E02 | Lats, straight arms, high pulley |
| 009 | Face Pull (Rope) | E02 | Rear delts, high pulley |
| 010 | Cable Rear Delt Fly | E02 | Rear delts, high pulley |
| 011 | Cable Lateral Raise (One Arm) | E02 | Side delts, low pulley |
| 012 | Cable Front Raise | E02 | Front delts, low pulley |
| 013 | Triceps Rope Pushdown | E02 | Triceps, high pulley |
| 014 | Triceps Straight Bar Pushdown | E02 | Triceps, straight bar |
| 015 | Single-Arm Reverse Pushdown | E02 | Triceps, one arm, underhand |
| 016 | Overhead Triceps Extension (Cable) | E02 | Triceps, pull from behind the head |
| 017 | Cable Curl (Straight Bar) | E02 | Biceps, low pulley |
| 018 | Cable Hammer Curl (Rope) | E02 | Biceps + forearms |
| 019 | Single-Arm Cable Curl | E02 | Biceps, one arm |
| 020 | Cable Chest Fly (One Arm) | E02 | Chest, high or mid pulley |
| 021 | Cable Crunch (Rope) | E02 | Abs, high pulley |
| 022 | Seated Chest Press | E03 | Chest, front delts, triceps |
| 023 | Single-Arm Chest Press | E03 | One arm at a time |
| 024 | Slow-Tempo Chest Press | E03 | 3-second lowering, controlled |
| 025 | Incline Chest Press | E04 | Upper chest, front delts, triceps |
| 026 | Single-Arm Incline Press | E04 | One arm at a time (iso-lateral) |
| 027 | Slow-Tempo Incline Press | E04 | 3-second lowering, controlled |
| 028 | Shoulder Press | E05 | Shoulders, triceps |
| 029 | Single-Arm Shoulder Press | E05 | One arm at a time |
| 030 | Neutral-Grip Shoulder Press | E05 | Side handles, easier on the shoulders |
| 031 | Seated Row | E06 | Back, chest against the pad |
| 032 | Single-Arm Seated Row | E06 | One arm at a time |
| 033 | Wide-Elbow Seated Row | E06 | Wide elbows, upper back |
| 034 | Pec Fly | E07 | Chest, facing the pad |
| 035 | Rear Delt Fly | E07 | Rear delts, facing the machine |
| 036 | Single-Arm Pec Fly | E07 | Chest, one arm |
| 037 | EZ Bar Preacher Curl | E08 | Biceps |
| 038 | Close-Grip Preacher Curl | E08 | Narrow grip, outer biceps |
| 039 | Wide-Grip Preacher Curl | E08 | Wide grip, inner biceps |
| 040 | Single-Arm Dumbbell Preacher Curl | E08 | Biceps, one arm (load_type: dumbbell) |
| 041 | Pulldown Machine | E09 | Push Day: push the handles from above down until the arms are straight (triceps, chest) |
| 042 | Standing Multi Flight Machine | E10 | Pull Day: stand facing the machine, arms spread then pulled down to the middle (lats). Arm angle set with the -1 to 6 dial |
| 043 | Dumbbell Bench Press | E11 | Chest, flat bench |
| 044 | Incline Dumbbell Press | E11 | Upper chest, incline bench |
| 045 | Dumbbell Shoulder Press | E11 | Shoulders, seated |
| 046 | Dumbbell Lateral Raise | E11 | Side delts |
| 047 | One-Arm Dumbbell Row | E11 | Back, one hand on the bench |
| 048 | Dumbbell Curl | E11 | Biceps |
| 049 | Dumbbell Hammer Curl | E11 | Biceps + forearms |
| 050 | Overhead Dumbbell Triceps Extension | E11 | Triceps |
| 051 | Dumbbell Shrug | E11 | Traps |
| 052 | Smith Bench Press | E12 | Chest, flat bench |
| 053 | Smith Incline Press | E12 | Upper chest, incline bench |
| 054 | Smith Shoulder Press | E12 | Shoulders, upright bench |
| 055 | Smith Bent-Over Row | E12 | Back |
| 056 | Smith Shrug | E12 | Traps |
| 057 | Smith Squat | E12 | Legs (quads, glutes) |
| 058 | Hack Squat | E13 | Legs (quads, glutes) |
| 059 | Narrow-Stance Hack Squat | E13 | Feet together, quad focus |
| 060 | Hack Machine Calf Raise | E13 | Calves, balls of the feet on the platform |
| 061 | Incline Walk | E14 | Routine: incline 3, speed 3.5-4 |
| 062 | Easy Walk / Cooldown | E14 | Easy walk at the end of the session |
| 063 | Interval Walk | E14 | Alternate fast and easy |
| 064 | 45-Degree Leg Press | E15 | Legs (quads, glutes, hamstrings) |
| 065 | Narrow-Stance Leg Press | E15 | Feet together, quad focus |
| 066 | Wide-Stance Leg Press | E15 | Wide feet, glutes and inner thighs |
| 067 | Single-Leg Press | E15 | One leg, match left and right |
| 068 | Leg Press Calf Raise | E15 | Calves, balls of the feet on the lower platform |
| 069 | Hack Squat (Back-Pad Mode) | E15 | Legs, shoulders under the pads |
| 070 | Seated Leg Curl | E16 | Hamstrings, seated, heels pulled down |
| 071 | Seated Lat Pull | E01 | Lats and mid back, low pulley, pull to the lower belly |

Tipe gerakan untuk rest default: **compound** = 001, 002, 003, 007, 022, 025, 028, 030, 031, 044, 057, 058, 064-067, 069, 071. **Core** = 021. **Cardio** = 061-063. Sisanya **isolasi**.

### 4.3 Otot per gerakan

Ditambahkan 2026-12-27 untuk peta otot di Progres (bagian 7) dan kesiapan otot. "Utama" dihitung 1 set, "bantuan" 0,5 set. Nama = enum `Muscle` di Rust: chest, shoulders, rearDelts, biceps, triceps, forearms, lats, upperBack, traps, lowerBack, abs, glutes, quads, hamstrings, calves.

| Kode | Utama | Bantuan |
| --- | --- | --- |
| 001-003 | lats | biceps, upperBack |
| 004 | lats, biceps | upperBack |
| 005 | lats | biceps |
| 006 | upperBack, lats | biceps, rearDelts |
| 071 | lats, upperBack | biceps, rearDelts |
| 007 | lats, upperBack | biceps |
| 008 | lats | triceps |
| 009 | rearDelts, upperBack | traps |
| 010 | rearDelts | upperBack |
| 011 | shoulders | traps |
| 012 | shoulders | chest |
| 013-016 | triceps | - |
| 017 | biceps | forearms |
| 018 | biceps, forearms | - |
| 019 | biceps | forearms |
| 020 | chest | shoulders |
| 021 | abs | - |
| 022-027 | chest | shoulders, triceps |
| 028-030 | shoulders | triceps |
| 031-032 | upperBack, lats | biceps, rearDelts |
| 033 | upperBack, rearDelts | lats, biceps |
| 034 | chest | shoulders |
| 035 | rearDelts, upperBack | traps |
| 036 | chest | shoulders |
| 037-040 | biceps | forearms |
| 041 | triceps, chest | shoulders |
| 042 | lats | upperBack, rearDelts |
| 043-044 | chest | shoulders, triceps |
| 045 | shoulders | triceps |
| 046 | shoulders | traps |
| 047 | lats, upperBack | biceps |
| 048 | biceps | forearms |
| 049 | biceps, forearms | - |
| 050 | triceps | - |
| 051 | traps | forearms |
| 052-053 | chest | shoulders, triceps |
| 054 | shoulders | triceps |
| 055 | upperBack, lats | biceps, lowerBack |
| 056 | traps | forearms |
| 057 | quads, glutes | hamstrings, lowerBack |
| 058 | quads, glutes | hamstrings |
| 059 | quads | glutes |
| 060 | calves | - |
| 061 | glutes, calves | hamstrings |
| 062 | calves | quads |
| 063 | quads, calves | glutes |
| 064 | quads, glutes | hamstrings |
| 065 | quads | glutes |
| 066 | glutes, quads | hamstrings |
| 067 | quads, glutes | hamstrings |
| 068 | calves | - |
| 069 | quads, glutes | hamstrings |
| 070 | hamstrings | calves |

## 5. Model data

### 5.1 Asset bawaan app (read-only, tidak di Firestore)

```
assets/seed/equipment.json   -- [{ id, name, loadType, defaultIncrementKg, photos: [file] }]
assets/seed/exercises.json   -- [{ code, name, equipmentId, note, kind, loadTypeOverride? }]
assets/seed/program.json     -- program default (bagian 3), disalin ke Firestore saat login pertama
assets/exercises/<kode>.svg     -- gambar gerakan, tampak samping, dengan orang (bagian 4.0)
assets/equipment_art/<ID>.svg   -- gambar alat, tampak depan, tanpa orang (bagian 4.0)
assets/equipment/*.jpg          -- foto asli alat
```

`kind`: `compound` | `isolation` | `core` | `cardio`.

### 5.2 Firestore

Semua data pengguna berada di bawah `users/{uid}`. Field waktu memakai `Timestamp`. Tanggal kalender memakai string `YYYY-MM-DD` (zona waktu perangkat).

```
users/{uid}
  displayName: string
  createdAt: Timestamp
  seedVersion: int                 -- versi program.json yang sudah di-seed (sekarang 6; v6 menambah `071` ke Pull A dan Pull B tanpa menimpa susunan pengguna; v4 menimpa 'mon' (Full Body 7 gerakan) dan membuat 'leg'; v5 menulis ulang semua program_days untuk judul/catatan Inggris, misal 'Cardio (optional)', aman karena program belum bisa diedit sampai M5)
  settings: {
    cycleStartDate: 'YYYY-MM-DD',  -- awal siklus 6 minggu (untuk deload)
    incrementOverrides: { E01: 5, ... },
    dumbbellWeightsKg: [2.5, 5, 7.5, ...],
    plateSizesKg: [2.5, 5, 10, 15, 20, 25],
    defaultRest: { compound: 120, isolation: 60, core: 45 },
    restSeconds: 60 | 90 | 120 | 180 | null, -- null = ikuti restSeconds tiap gerakan di program (M3)
    weeklyGoal: 4,                 -- target latihan per minggu untuk streak (M5)
    proteinGoalG: 120, waterGoalMl: 2500,
    keepScreenOn: true,            -- layar tetap menyala selama sesi
    reminder: { weekdays: [1, 3], hour: 17, minute: 0 } | null  -- pengingat gym mingguan
  }

users/{uid}/program_days/{dayId}  -- dayId = 'mon'..'sun', 'leg' (Leg Day, sejak seed v4)
  weekday: int                     -- 1=Senin ... 7=Minggu, 8=Leg Day (hanya urutan; tipe hari dipilih pengguna)
  title: string                    -- 'Full Body', 'Push A', ... ; null/'' = hari rest
  treadmill: { exerciseCode, minutes, incline, speedKmh } | null
  edited: bool                     -- true setelah diubah pengguna (M5); reset seed berikutnya harus melewati hari ini
  exercises: [                     -- array terurut; diedit dan ditulis utuh
    { exerciseCode, sets, repsMin, repsMax, restSeconds }
  ]

users/{uid}/sessions/{sessionId}   -- sessionId = tanggal 'YYYY-MM-DD' (1 sesi per hari, bisa dilanjutkan)
  date: 'YYYY-MM-DD'
  dayId: string                    -- program_days yang dipakai (dipilih pengguna lewat tipe + varian)
  dayType: 'full_body' | 'push' | 'pull' | 'leg' | 'rest'  -- tipe hari pilihan pengguna (M3; leg sejak 2026-12-24)
  title: string                    -- salinan judul hari (untuk laporan/riwayat)
  startedAt: Timestamp
  finishedAt: Timestamp | null
  pausedAt: Timestamp | null       -- waktu workout sedang di-pause sejak ini (v1.1.3)
  pausedSeconds: int               -- total jeda yang sudah selesai; durasi = selesai - mulai - jeda
  restSeconds: int                 -- rest yang terpakai sampai batas rencananya (v1.2.0; tidak ada di sesi lama)
  overRestSeconds: int             -- "over-rest": rest yang melewati batas, maks 15 menit per rest (v1.2.0)
  rest: { startedAt, endsAt, next } | null  -- rest yang sedang berjalan (ms), supaya tetap terhitung bila app ditutup sistem
                                   -- hari istirahat (v1.1.3): dayId = dayType = 'rest', title 'Rest Day', startedAt null, tanpa set; bukan latihan
  skipped: ['017', ...]            -- kode gerakan yang dilewati (Lewati / Ke treadmill / Selesaikan)
  swaps: { '001': '003' }          -- ganti variasi, hanya untuk sesi ini (kode program → kode pengganti)
  extras: { '045': { sets, repsMin, repsMax, restSeconds, addedAt } }  -- gerakan tambahan hanya untuk sesi ini ("Tambah gerakan"), urut menurut addedAt
  note: string | null

users/{uid}/sets/{setId}           -- koleksi datar agar query per gerakan mudah; setId = '{sessionId}_{kode}_{noSet}' (catat ulang = timpa)
  sessionId: string
  date: 'YYYY-MM-DD'
  performedAt: Timestamp
  exerciseCode: string
  setNumber: int
  weightKg: number | null
  reps: int | null
  rir: int | null                  -- opsional, 0-4

users/{uid}/cardio/{cardioId}     -- cardioId = '{sessionId}_{kode}'
  sessionId: string | null
  date: 'YYYY-MM-DD'
  exerciseCode: string             -- 061-063
  minutes: int
  incline: number | null
  speedKmh: number | null
  distanceKm: number | null

users/{uid}/body_weight/{YYYY-MM-DD}  -- ID = tanggal → otomatis 1 entri per hari (simpan lagi = timpa)
  date: 'YYYY-MM-DD'               -- sama dengan ID; dipakai untuk urutan (M4)
  weightKg: number                 -- dibulatkan 1 desimal

users/{uid}/nutrition/{YYYY-MM-DD}    -- total harian, ditulis dengan FieldValue.increment (M5)
  date: 'YYYY-MM-DD'
  proteinG: int
  waterMl: int
```

Query penting:

- Auto-fill beban terakhir: `sets where exerciseCode == X orderBy performedAt desc limit 10`, lalu ambil set dari `sessionId` terbaru.
- Riwayat (M4): `sessions orderBy date desc limit n` (30 per halaman, "Muat lebih banyak"), lalu `sets` dan `cardio` `where date >= tanggal sesi tertua`. Sesi tanpa set, treadmill, maupun `finishedAt` tidak ditampilkan. Detail: `sessions/{id}`, `sets where sessionId == id`, `cardio where sessionId == id`.
- Berat badan (M4): `body_weight orderBy date desc limit 180`. Jangan `orderBy __name__ desc`: butuh index komposit (FAILED_PRECONDITION di perangkat), field `date` cukup dengan index otomatis.
- Grafik dan rekor per gerakan: `sets where exerciseCode == X` (diurutkan di klien) dan data berat badan di atas.
- Tab Progress: `sessions` terbaru dan `sets where date >= Senin 52 minggu lalu`.

Index komposit disimpan di `firestore.indexes.json` (minimal `sets: exerciseCode ASC, performedAt DESC`) dan di-deploy lewat Firebase CLI.

Seed: saat login pertama (`seedVersion` belum ada), tulis `program_days` dari `program.json` dan `settings` default dalam satu batch.

Migrasi seed (M3, `seedVersion` 1 → 2): daftar dumbbell diganti ke 2,5-30 kg **hanya jika** masih kosong atau sama persis dengan default v1 (daftar yang sudah diubah pengguna tidak disentuh), lalu `seedVersion` dinaikkan.

Migrasi `seedVersion` 5 → 6 (v1.1.7, 2026-12-29): `071` Seated Lat Pull ditambahkan ke `wed` (Pull A) dan `fri` (Pull B), tepat setelah gerakan terakhir di mesin Lat Pulldown, atau di akhir. Hari yang sudah diedit pengguna tetap utuh; hari yang sudah punya `071` dilewati.

### 5.3 Security Rules

Disimpan di `firestore.rules`:

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{uid}/{document=**} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
    }
  }
}
```

Semua path lain ditolak secara default. Rules diuji dengan Firebase Emulator: `tools/firestore-rules` (`npm test`, project `demo-gym-tracker`), juga di CI (M6).

### 5.4 Format file backup (export/import)

```json
{
  "format": "gym-tracker-backup",
  "schemaVersion": 1,
  "exportedAt": "2026-12-21T10:00:00Z",
  "settings": { },
  "programDays": [ ],
  "sessions": [ ],
  "sets": [ ],
  "cardio": [ ],
  "bodyWeight": [ ],
  "nutrition": [ ]
}
```

Rust memvalidasi dan memigrasikan file sebelum diimpor (bagian 6). Dart hanya membaca/menulis file dan menulis ke Firestore.

## 6. Rust core (`gym_core`)

Crate murni. API di bawah adalah rancangan awal. Nama boleh disesuaikan dengan konvensi `flutter_rust_bridge`, tapi perilakunya harus sama.

```rust
pub enum LoadType { Selectorized, PlateLoaded, Dumbbell, Cardio }
pub enum ExerciseKind { Compound, Isolation, Core, Cardio }

pub struct LoadConfig {
    pub load_type: LoadType,
    pub increment_kg: f64,            // selectorized / plate_loaded (total)
    pub dumbbell_weights_kg: Vec<f64>,
}

pub struct SetResult { pub weight_kg: Option<f64>, pub reps: Option<u32>, pub rir: Option<u8> }
pub struct Target { pub sets: u32, pub reps_min: u32, pub reps_max: u32 }

pub enum Suggestion {
    NoData,                                        // belum pernah dicatat
    Hold { weight_kg: f64, reason: String },       // pertahankan beban, kejar reps
    Increase { from_kg: f64, to_kg: f64, reason: String },
    Deload { to_kg: f64, sets: u32, reason: String },
}

pub fn suggest_next(target: Target, last_session: Vec<SetResult>, load: LoadConfig, week_in_cycle: u32) -> Suggestion;
pub fn next_weight(current_kg: f64, load: &LoadConfig) -> f64;
pub fn week_in_cycle(cycle_start: String, today: String) -> u32;   // 'YYYY-MM-DD', minggu 1..6 berulang
pub fn default_rest_seconds(kind: ExerciseKind) -> u32;
pub fn estimate_1rm(weight_kg: f64, reps: u32) -> f64;               // rumus Epley
pub fn exercise_stats(sets: Vec<SetRecord>) -> ExerciseStats;        // beban maks & e1RM per tanggal
pub fn weekly_summary(sessions: Vec<SessionRecord>, sets: Vec<SetRecord>) -> Vec<WeekSummary>; // jumlah sesi & volume per minggu
pub fn validate_backup(json: String) -> Result<BackupSummary, BackupError>;
pub fn migrate_backup(json: String) -> Result<String, BackupError>;  // ke schemaVersion terbaru
pub fn session_choices(plan: Vec<PlanItem>, done_codes: Vec<String>, skipped_codes: Vec<String>) -> SessionChoices; // pemilih alat sesi (2026-12-23, skipped M3)
pub fn suggest_day(history: Vec<DayPick>) -> DaySuggestion;          // tipe hari yang disarankan (M3)
pub fn weight_trend(entries: Vec<WeightEntry>) -> Result<WeightTrend, DateError>; // tren berat badan (M4)
```

Aturan `weight_trend` (M4, 2026-12-24):

1. `entries` = `{ date, weight_kg }` urutan bebas; tanggal sama → entri terakhir yang dipakai. `points` diurutkan menurut tanggal, masing-masing dengan `average_kg` = rata-rata 7 hari kalender terakhir (tanggal itu dan 6 hari sebelumnya).
2. `latest` = entri terbaru. `change_from_previous_kg` = selisih dengan entri sebelumnya. `change_7d_kg` = selisih dengan entri terakhir yang berumur ≥ 7 hari. `change_total_kg` = selisih dengan entri pertama (hanya jika ≥ 2 entri). Tanpa data pembanding → kosong (UI menampilkan "–").
3. `average_7d_kg` = `average_kg` titik terbaru; `min_kg` dan `max_kg` dari semua entri. Daftar kosong → semua kosong. Tanggal tidak valid → `DateError`.

Aturan `suggest_day` (M3, jawaban pemilik 2026-12-24):

1. `history` = tipe + varian sesi sebelum hari ini, terbaru dulu.
2. Rotasi **Push → Pull → Leg Day → Full Body → Push ...** dari tipe sesi terakhir (Leg Day ditambahkan 2026-12-24). Tanpa riwayat → Push A. Leg Day dan Full Body tidak punya varian.
3. Varian Push dan Pull bergantian per tipe: varian terakhir A → B, selain itu A. `push_variant` dan `pull_variant` diisi juga supaya UI bisa menyarankan varian saat pengguna memilih tipe lain.
4. `reason` (bahasa Inggris sejak 2026-12-24), misal "Last workout was Pull A, so Leg Day is up next." atau "No workouts logged yet, start with Push."

Aturan `session_choices` (ditambahkan 2026-12-23 atas permintaan pemilik: pengguna boleh memilih alat karena alat bisa sedang dipakai orang, tapi awal sesi tidak boleh sembarangan):

1. Gerakan cardio dikeluarkan (treadmill punya langkah sendiri di akhir). Kode ganda diabaikan.
2. **Tidak ada yang terkunci** (pemilik 2026-12-28): semua gerakan tersisa selalu boleh dipilih. Aturan compound hanya menentukan rekomendasi: sampai `min(2, jumlah compound hari itu)` compound selesai, yang direkomendasikan adalah compound pertama yang belum selesai (urut program).
3. Setelah itu yang direkomendasikan adalah gerakan pertama yang belum selesai.
4. Alat dari gerakan `Recommended` juga `Recommended`.
5. Alat `Done` jika semua gerakannya selesai.
6. `hint` berisi teks petunjuk berbahasa Inggris untuk UI (misal "Best start: 2 compound exercises while you are fresh").
7. (M3) Gerakan di `skipped_codes` berstatus `Skipped` dan tidak lagi bisa dipilih. Compound yang dilewati mengecilkan jumlah pembuka: `min(2, compound yang tidak dilewati)`. Alat `Done` jika ada gerakannya yang selesai dan sisanya selesai/dilewati, `Skipped` jika semuanya dilewati.
8. `start_equipment`: kartu slider awal, **paling banyak 3** (`START_OPTIONS`): alat `Recommended`, lalu alat yang punya compound, lalu sisanya (urut program).

Aturan `suggest_next`:

1. `week_in_cycle == 6` → `Deload`: beban −15% dibulatkan **ke bawah** ke langkah beban yang valid, set −1 (minimal 1).
2. Tidak ada set dengan beban dan reps → `NoData`.
3. Jumlah set tercatat < `target.sets` → `Hold` ("selesaikan semua set dulu").
4. Semua set `reps >= reps_max` dan (`rir` kosong **atau** `rir >= 1`) → `Increase` ke `next_weight`.
5. Selain itu → `Hold` dengan beban terberat sesi terakhir.

**Top set (M3):** jika set terakhir lebih berat dari semua set lain (pemilik menaikkan beban di set terakhir untuk mencari failure), set itu tidak ikut cek beban terberat, reps, dan RIR di aturan 4-5 (progresi dihitung dari beban set kerja), tapi tetap dihitung di jumlah set (aturan 3).

Aturan `next_weight`:

- `Selectorized` / `PlateLoaded`: `current + increment_kg`.
- `Dumbbell`: nilai pertama di `dumbbell_weights_kg` yang lebih besar dari `current`. Jika sudah maksimal, kembalikan `current`.
- `Cardio`: `current`.

Tes wajib (`cargo test`): semua cabang aturan di atas, pembulatan deload, dumbbell di batas atas daftar, `week_in_cycle` lintas bulan/tahun, backup valid/rusak/versi lama. Tambahkan property test (`proptest`) untuk `next_weight` (hasil tidak pernah lebih kecil dari input).

String alasan (`reason`) ditulis dalam bahasa Inggris (sejak 2026-12-24), karena langsung ditampilkan di UI. Angka memakai titik desimal (`42.5`).

Catatan implementasi (M2, 2026-12-23):

- Struktur crate: logika murni di `rust/src/{progression,stats,backup,date}.rs` (dengan unit test), `rust/src/api/` hanya pembungkus tipis yang diekspos ke Dart, tipe di `rust/src/api/model.rs`. Enum berdata (`Suggestion`, `BackupError`) menjadi sealed class Dart lewat `freezed`.
- Kasus tepi yang diputuskan: minggu 6 tanpa data → `NoData`; aturan 4 tanpa langkah lebih berat (dumbbell teratas, cardio) → `Hold`; deload tidak pernah di bawah langkah terkecil dan tidak di atas beban sekarang; `week_in_cycle` sebelum tanggal awal = minggu 1.
- Fungsi bertanggal mengembalikan `Result<_, DateError>` (tanggal tidak valid dilempar sebagai exception di Dart). `exercise_stats` dan `weekly_summary` mengembalikan `Result` karena itu.
- `SessionRecord` = `{ id, date }`. `weekly_summary` mengisi minggu kosong di antara data dengan 0.
- Backup: error `InvalidField` menyertakan path seperti `sets[3].reps`. Field tak dikenal dipertahankan. `migrate_backup` punya kerangka langkah per versi; saat ini hanya schema v1, jadi belum ada migrasi nyata.
- Tes Dart `test/rust_core_test.dart` memanggil library Rust build host (`cargo build` dulu; CI melakukannya).

Tambahan M5 (2026-12-27), `rust/src/api/insights.rs`:

| Fungsi | Isi |
| --- | --- |
| `muscle_report`, `day_readiness` | Set efektif 7 hari dan perkiraan pemulihan per otot (otot bantu = 1/2 set); kesiapan tiap tipe hari |
| `personal_records`, `check_record` | Rekor beban dan estimasi 1RM; cek rekor saat set disimpan |
| `compare_sessions`, `volume_picture` | Perbandingan dengan sesi sebelumnya di hari program yang sama; volume sebagai benda nyata |
| `consistency`, `badges` | Streak mingguan: minggu di bawah target hanya menjeda, minggu kosong mengakhiri; target streak berikutnya; lencana |
| `overload_report` | Beban set pertama/terakhir sesi terbaru, terberat, dan jumlah overload per gerakan (v1.1.3) |
| `plates_per_side`, `warmup_sets` | Susunan plat per sisi dan set pemanasan |

## 7. Layar dan fitur

### MVP

0. **Pembuka dan welcome** (pemilik 2026-12-28, v1.1.2)
   - Animasi pembuka ±2 detik hanya saat app dimulai dari keadaan tertutup, bukan saat kembali dari minimize: dimulai persis seperti launch screen Android, piringan dipasang ke barbel, cincin digambar, lalu app terbuka dari tengah. Tap = lewati; dimatikan bila sistem meminta gerak dikurangi. Kode: `lib/app/launch_intro.dart`.
   - Tiga halaman welcome sebelum login, sekali per pemasangan (`lib/data/first_run.dart`); bisa dibuka lagi dari Settings → App → "Welcome pages".
0. **Login**: tombol "Masuk dengan Google". Katalog tetap bisa dibuka tanpa login.
   - **Mode simulasi (hanya build debug)**: kolom username (default "Fauzan") tanpa password, untuk uji di emulator. Memakai Firebase Anonymous Auth + `displayName`; data terikat ke instalasi itu dan terpisah dari akun Google. Tidak muncul di build rilis (`kDebugMode`).
1. **Hari Ini** (tab utama, diperbarui 2026-12-23, M3 2026-12-24)
   - Sapaan + tanggal, indikator sinkron, menu Pengaturan dan Keluar.
   - Strip minggu Sen-Min: hari ini disorot lime, kartu pendek dengan lencana kecil di tepi bawah: **Ph** (Push), **Pl** (Pull), **L** (Leg), **Fb** (Full Body), **C** (treadmill saja), dan **R** merah di kartu abu lebih terang untuk hari istirahat (hari lewat tanpa latihan, setelah latihan pertama; pemilik 2026-12-28). Lencana latihan **hari ini** lime, R selalu merah (v1.1.6), dan muncul begitu workout dimulai atau Rest Day dipilih (pemilik 2026-12-29).
   - **Rest Day** (pemilik 2026-12-29, menggantikan "Just treadmill today"): tombol di bawah "Start workout" selama belum ada yang dicatat. Kartu workout terkunci (blur + gembok + kalimat santai, berganti tiap hari); tap gembok = konfirmasi santai, lalu hari dibuka lagi (v1.1.5). Hari istirahat tidak dihitung sebagai latihan di mana pun.
   - **Kartu "Pilih latihan"** (M3): tipe hari **dipilih pengguna**, tidak lagi dari jadwal hari. 4 tile Push / Pull / Leg Day / Full Body dengan ikon siluet tubuh yang menyorot otot yang dilatih (`assets/icons/day_*.svg`, dibuat oleh `tools/illustrations/day-icons.mjs`, warna `currentColor`; 2026-12-24); tipe saran `suggest_day` diberi tag **"DISARANKAN"** + alasannya. Chip varian A/B untuk Push/Pull (default = saran). Lalu jumlah gerakan/set/treadmill, deretan gambar alat, tombol "Mulai latihan".
   - **Ring progres** selalu tampil, menghitung **gerakan + treadmill** (pemilik 2026-12-24: "5 alat + 1 treadmill = 6"; Full Body 7 + 1 = 8, Leg Day 4 + 1 = 5). Gerakan tambahan sesi ikut dihitung.. Label = langkah yang dicatat / total, gerakan dilewati ditulis "n dilewati".
   - Setelah ada set tercatat (atau sesi selesai) tipe hari terkunci: tag "LATIHAN HARI INI" / "SELESAI", tombol "Lanjutkan latihan" / "Lihat ringkasan". Sesi yang sudah dimulai tapi belum ada set masih bisa ganti tipe.
   - **Tombol kecil "Reset"** di samping tag (selama ada sesi hari ini) + dialog konfirmasi: menghapus dokumen sesi, semua set dan treadmill hari itu, lalu kartu kembali ke "Pilih latihan" (pemilik 2026-12-24, menggantikan pertanyaan soal "Batal").
   - Ringkasan "Minggu ini" (sesi, set, kg volume) dan **"Laporan terakhir"**: 5 sesi terakhir (tanggal, ikon + judul, gerakan, set, volume).
2. **Sesi Latihan** (layar penuh, alur diperbarui 2026-12-23 atas permintaan pemilik, lengkap di M3 2026-12-24)
   0. **Waktu workout** (pemilik 2026-12-29, tata letak v1.1.5): tombol bulat kecil berisi menit di header, di sebelah judul. Tap = popup jam bulat "HH : MM : SS" di atas latar abu, dengan titik yang mengelilingi lingkaran (1 putaran = 1 detik) dan tombol pause. Selama di-pause tampil halaman sendiri: hitungan lama jeda, kalimat santai yang berganti (ibadah, ke toilet, minum), tombol lanjut; pause juga menghentikan rest yang sedang berjalan. Sumbernya dokumen sesi, jadi tetap benar setelah app ditutup. Durasi di ringkasan dan riwayat tidak menghitung jeda. Gambar gerakan selalu tampil: di layar pendek berdampingan dengan nama gerakan.
   1. **Slider alat awal** (sesi baru): "Which machine first?", 3 kartu geser dari `start_equipment` ("START HERE" / "ALSO GOOD"). Hanya saran: semua alat bebas dipilih lewat "See all machines" (pemilik 2026-12-28).
   2. **Pilih alat**: kartu alat hari itu (dikelompokkan per alat). Status dari Rust `session_choices` (bagian 6): "START HERE", tersedia, "DONE", "SKIPPED"; tidak ada yang terkunci. Petunjuk di atas (misal "Mulai dengan 2 gerakan compound selagi tenaga penuh"). Tombol bawah "Selesaikan" dan **"Ke treadmill"**. Tap alat SELESAI/DILEWATI → sheet "Batalkan" (hapus set hari ini, gerakan bisa diulang) / "Kerjakan lagi".
   3. **Animasi alat** (8.1): gambar alat muncul di tengah, lalu mengecil ke header di samping nama alat.
   4. **Tengah**: pilihan gerakan hari itu di alat tersebut (jika lebih dari 1, misal Cable Station), lalu gambar gerakan, kode, nama, catatan, tombol **"Ganti variasi"** (sheet gerakan lain di alat yang sama; disimpan di `swaps`).
   5. **Bawah**: target set × reps, tombol **"Lewati"**, chip saran progresi Rust (`suggest_next`, tap = alasan), catatan sesi terakhir, **2 kolom beban**: "SET 1–n" (set kerja) dan "SET TERAKHIR" (default = beban set kerja, disorot jika lebih berat), reps per set (−/+) dengan **centang per set** (centang = mulai timer rest), **RIR 0-4+** (opsional), lalu **geser kiri→kanan untuk simpan**.
   6. Setelah geser: semua set gerakan itu ditulis sekaligus (fire-and-forget), timer rest ke alat berikutnya, snackbar "{gerakan} tersimpan (n set)" + **"BATALKAN"** (6 detik). Jika masih ada gerakan yang boleh di alat yang sama → pilihan gerakan (crossfade); jika tidak → kembali ke pilih alat.
   7. Semua gerakan selesai/dilewati, atau "Ke treadmill" (konfirmasi; gerakan yang belum dikerjakan ditandai dilewati) → **treadmill** (menit, incline, speed terisi dari program; geser untuk simpan atau "Lewati") → **ringkasan** (animasi: partikel lime menyebar + gelombang cincin, lingkaran tumbuh, centang tergambar; gerakan, set, volume, durasi, jumlah dilewati) dan sesi ditandai selesai (`finishedAt`). "Selesaikan" juga menandai sisa gerakan dilewati.
   - **Tambah gerakan** (pemilik 2026-12-24): kartu "Tambah gerakan" di grid alat dan banner "Semua gerakan beres. Masih ada tenaga?" di langkah treadmill membuka sheet dua langkah: **pilih alat** (grid, bisa dicari lewat nama alat, gerakan, atau otot), lalu **pilih variasi gerakan** di alat itu (non-cardio, belum ada di rencana; pemilik 2026-12-28). Gerakan tambahan hanya untuk sesi itu (`sessions.extras`), program tidak berubah. Target = target gerakan itu di program jika ada, selain itu 3 set (compound 8-12 / 120 dtk, isolasi 10-15 / 60 dtk, core 12-15 / 45 dtk). "Lewati" pada gerakan tambahan = menghapusnya (dengan "BATALKAN"). Hari treadmill saja tidak menawarkan tambahan. Untuk latihan lebih singkat tetap pakai "Lewati" / "Ke treadmill".
   - **Alur alat** (pemilik 2026-12-29, v1.1.7): setelah satu alat selesai muncul slider lagi: 1 rekomendasi, 1 alternatif, 1 "Choose another machine" (membuka grid semua alat). Tombol panah melingkar di halaman gerakan membuka grid yang sama; input yang belum disimpan tidak hilang. Back dari halaman gerakan = home; "Continue workout" membuka lagi alat terakhir (`sessions.currentEquipment`).
   - **Timer rest** (pemilik 2026-12-28): begitu set dicentang atau gerakan disimpan, **timer layar penuh langsung terbuka** dengan tombol **"Minimize"**. Setelah diminimalkan: banner di atas layar (sisa waktu, "+30 dtk", lewati); selesai → banner hilang + getar (banner lime dihapus, pemilik 2026-12-29). Di luar layar sesi: **bulatan rest** di kanan bawah di atas navigasi (sisa waktu; lewat waktu = merah dan minus, maks. 15 menit; tap = kembali ke sesi). Durasi = Pengaturan `restSeconds`, atau `restSeconds` gerakan di program jika "Ikuti program". Notifikasi lokal (8.2).
   - Isi otomatis: beban dari saran Rust (Increase/Hold/Deload; gerakan baru = langkah beban terkecil); reps = reps sesi terakhir jika beban ditahan, selain itu batas bawah rentang (deload: batas atas, set dikurangi).
3. **Riwayat** (M4, 2026-12-24): tab sendiri. Judul + "n sesi · x kg volume", dikelompokkan per bulan ("Desember 2026 · n sesi"). Tiap kartu: blok tanggal, ikon + judul, "x gerakan · y set · treadmill z mnt · m menit", volume di kanan, tag "HARI INI" / "BELUM SELESAI" di baris sendiri. 30 sesi per halaman + "Muat lebih banyak". Kartu "Laporan terakhir" di Hari Ini juga membuka detail.
   - **Detail sesi** (`/history/:id`, di luar tab): ikon + judul, tag SELESAI/BELUM SELESAI, "tanggal · jam mulai–selesai", kartu statistik (gerakan, set, kg volume, menit), kartu per gerakan (gambar, kode, nama, volume, baris "SET n · 40 kg × 12 · RIR n"; set terakhir yang lebih berat diberi tag "TOP SET"), kartu treadmill ("20 menit · incline 3 · 3,6 km/jam · ≈ 1,2 km"), dan chip gerakan yang dilewati. Sesi yang sudah direset → "Sesi ini sudah tidak ada".
4. **Progress** (M5, 2026-12-27): tab sendiri. Streak dengan cincin menuju target bertahap (5, 10, 20, 30 minggu, 1 tahun, 1,5 tahun, 2 tahun, lalu tiap tahun; pemilik 2026-12-29) + batang target minggu ini, peta tubuh (Recovery / 7 days, tap otot = rincian), volume per minggu, rekor, kotak hari latihan 16 minggu, lencana. Semua dihitung Rust.
   - **"Track your progressive overload"** (pemilik 2026-12-29, paling bawah, menggantikan grafik 1RM di tab ini; grafiknya tetap ada di detail gerakan): per alat, tiap gerakan dengan beban sekarang dan terberat. Set terakhir lebih berat dari set pertama di sesi yang sama = overload ("40 → 45 kg" lime + jumlah overload); sama atau lebih ringan = hanya beban.
   - **Detail gerakan** (`/exercise/:kode`, dari katalog, riwayat, rekor): gambar bergerak, peta otot, beban terberat, estimasi 1RM, grafik, riwayat set.
   - **Hari Ini** mendapat bar "n% rested" di tiap tile dan kartu **Protein + Water** (tangki yang terisi; tombol cepat +5/+20/+100 g dan +200/+500/+1000 ml, plus satu tombol ± untuk mengetik jumlah lalu Add / Subtract, tidak pernah di bawah 0; semua dengan UNDO; pemilik 2026-12-28).
   - **Sesi**: gambar gerakan bergerak; tombol "Warm-up" / "Plates & warm-up"; animasi **"New record!"** (sekali per gerakan, dibanding semua hari sebelum hari ini); banner timer bisa dibuka menjadi **timer layar penuh** (cairan surut, getar 3 detik terakhir); ringkasan dengan peta otot, perbandingan, rekor, dan **"Share picture"**; layar tetap menyala.
5. **Katalog**: daftar alat (gambar alat tampak depan), lalu detail alat berisi variasi gerakan lengkap dengan kode dan gambar gerakannya. Foto asli bisa dibuka dengan tap. Ada pencarian berdasarkan kode atau nama. Membuka detail alat memakai animasi yang sama (8.1).
6. **Weight** (M4, 2026-12-24; tab "Berat" diganti "Weight" atas permintaan pemilik). Petunjuk "Timbang di hari dan jam yang sama, misal Sabtu pagi sebelum sarapan." **Kartu "Tren berat"** di atas: grafik garis berat badan (CustomPainter, 1 seri lime tanpa legenda, area tipis, titik per timbangan, nilai terakhir di ujung garis, grid tipis + label kg dan tanggal, jarak sumbu x sebanding waktu), tap/geser = garis bantu + tooltip "Sab, 12 Des · 133 kg". Chip rentang 1 bln / 3 bln / Semua muncul bila data > 31 hari. Lalu Kartu "HARI INI" dengan tag TERSIMPAN / BELUM DICATAT, stepper ±0,1 kg (tap angka untuk mengetik, 20-300 kg; default = berat hari ini, atau catatan terakhir, atau 70), tombol "Simpan" / "Perbarui" / "Sudah tersimpan". Di bawahnya 3 kotak tren dari Rust `weight_trend` ("Dari sebelumnya", "7 hari", "Sejak awal") + "Rata-rata 7 hari · rentang". Daftar "Catatan" (tanggal, selisih dengan catatan sebelumnya, berat; ini juga tampilan tabel grafik); tap → sheet ubah / "Hapus catatan ini". Tombol **"Tanggal lain"** → date picker (sampai hari ini) untuk mencatat timbangan lama; tanggal yang sudah ada membuka sheet ubah. Grafik per gerakan menyusul di Progres (M5).
   - **Navigasi** (M4): 4 tab bawah: Hari Ini, Riwayat, Weight, Katalog.
   - **Treadmill** (M4): di langkah treadmill ada chip variasi alat yang sama (Incline Walk / Easy Walk / Interval Walk, 061-063); gambar ikut berganti dan kode yang dipilih yang dicatat. Perkiraan jarak "≈ x km dengan kecepatan ini" (menit × speed). Tombol **"Hari ini treadmill saja"** dihapus di v1.1.3 (diganti Rest Day); sesi lamanya tetap terbaca: sesi hari kardio ("Cardio (opsional)", tanpa gerakan, ring 0/1), dikunci setelah dimulai; bisa direset seperti biasa.
   - Stream yang gagal sebelum ada data menampilkan pesan "Gagal memuat ..." (bukan spinner tanpa akhir, karena Riverpod mencoba ulang di belakang).
7. **Pengaturan** (lengkap di M5: target, pengingat, layar menyala, program, dumbbell, plat, kenaikan beban per alat, siklus, backup, akun; editor hari di `/settings/program/:dayId`: seret = urutkan, geser = hapus, tap = target, kembalikan ke bawaan): rest time 60 / 90 / 120 / 180 dtk / "Custom" (10-900 dtk, v1.1.3) / "Ikuti program" (sudah ada sejak M3, layar `/settings` dari menu beranda), edit program (tambah, hapus, urut ulang gerakan; ubah set, reps, rest), kenaikan beban per alat, daftar dumbbell, tanggal awal siklus, export dan import JSON, logout.

### Fase 2 (opsional, jangan dikerjakan sebelum MVP selesai)

- ✅ Pelacak protein + air minum (2026-12-27).
- ✅ Pengingat jam gym lewat notifikasi lokal (2026-12-27).
- Firebase App Check.
- Build iOS.

## 8. Aturan UI

### 8.1 Animasi pergantian alat

Urutan saat berpindah ke alat lain:

1. **Muncul ke arah layar**: gambar alat (tampak depan) muncul di tengah, membesar dari kecil dan pudar ke jelas, seolah mendekat ke layar.
2. **Mengecil ke header**: gambar alat menyusut dan bergeser ke header atas, lalu menetap sebagai ikon di samping nama alat (shared-element transition).
3. **Gambar gerakan masuk**: gambar gerakan (dengan orang) muncul di tengah halaman.

Aturan:

- Total durasi ±1-1,2 detik. Bisa di-skip dengan tap. Tidak boleh menghalangi input.
- Jika gerakan berikutnya memakai **alat yang sama** (termasuk "Ganti Variasi"), langkah 1-2 dilewati. Hanya gambar gerakan yang berganti (crossfade).
- Ikuti pengaturan "kurangi animasi" di sistem (`MediaQuery.disableAnimations`). Jika aktif, cukup crossfade singkat.
- Implementasi di Flutter: `AnimationController` + `Hero`/overlay untuk perpindahan ke header. Sebaiknya prototipe dulu sebelum dipakai di semua layar.

### 8.1a Gaya visual (2026-12-23)

- Palet dari pemilik: primary `#CCFF00`, on-primary `#0A0A0A`, surface `#0F1115`, surface-alt `#181B21`, surface-muted `#2A2F38`, on-surface `#F0F2F5`, on-surface-variant `#9CA3AF`, border `#22262E`, error `#FF3B30`, chart-1..5 `#CCFF00 #A3CC00 #7A9900 #526600 #293300`. Token di `lib/app/theme.dart`.
- Referensi: mockup app fitness gelap + neon lime dari pemilik dan awesome-mobile-design-md (`midnight-pro`): permukaan berlapis tanpa bayangan berat, kartu radius 20, tombol pil, tekan = scale 0.97.
- Font judul dan angka: **Archivo** (OFL, `assets/fonts/`), dibundel supaya jalan offline (2026-12-27).
- Navigasi: bar mengambang 5 tab (Today, History, Progress, Weight, Catalog) dengan penanda pegas; pindah tab bergeser sesuai arah.
- Angka stepper bergulir seperti odometer, tahan tombol = berulang. Pegas kecil dipakai pada tekan, geser-simpan, dan penanda tab (2026-12-27; menggantikan aturan lama "tidak memantul" untuk elemen yang disentuh).
- **Gambar gerakan bergerak**: `tools/illustrations/animate.mjs` → `assets/motion/<kode>.json`, digambar `ExerciseMotion`. Saat "kurangi animasi" aktif tampil SVG diam dan semua animasi berulang berhenti.
- Gerak lain: 150/220/420 ms, easeOutCubic / easeInOutCubicEmphasized. Daftar masuk bertahap (stagger 55 ms). Semua animasi menghormati "kurangi animasi".

### 8.2 Umum

- Tombol besar, mudah ditekan satu tangan, kontras tinggi, tema gelap sebagai default (Material 3).
- Tanpa efek overscroll "stretch" Android 12+ (halaman tidak melar seperti jelly saat ditarik melewati ujung; pemilik 2026-12-24).
- Timer rest berbasis **waktu selesai** (`endsAt`), bukan hitungan tick, supaya tetap akurat saat app di background. Jadwalkan notifikasi lokal di `endsAt`, dan batalkan jika timer di-skip.
  - Implementasi v1.1.3 (menggantikan `zonedSchedule` M3): foreground service native `RestService.kt` (tipe `specialUse`, channel `gymtracker/rest`). Alasan: di HP pemilik (Infinix, XOS) notifikasi "Rest over" tidak pernah muncul saat app lain terbuka; app di latar belakang diduga dibekukan sistem. Service menampilkan hitung mundur (kanal `rest_countdown`) dan di `endsAt` memunculkan "Rest over" (kanal `rest_done`, prioritas tinggi = popup). Alarm presisi menjadi cadangan jika prosesnya dimatikan. `flutter_local_notifications` tinggal untuk pengingat gym dan izin notifikasi.
  - v1.1.9.1 (menggantikan kartu overlay `RestPopup` v1.1.7-1.1.9): XOS membekukan app sekitar 5 detik setelah app lain dibuka, walau ada foreground service. Akhir rest juga dipasang dengan `AlarmManager.setAlarmClock`, yang membangunkan app. Satu gaya saja: notifikasi `rest_done` (prioritas tinggi, full-screen intent saat HP dipakai). Izin baterai dijelaskan sekali saat sesi dibuka dan di Settings → "Rest alert over other apps".
  - v1.2.0 (pemilik 2026-12-30): **masuk halaman sesi = training**, jadi semua rest berhenti (bulatan, "Continue workout", atau ketuk notifikasi "Rest over", yang membuka sesi langsung). Rest yang habis saat halaman sesi terlihat tidak punya over-rest. Layar mati atau app lain: waktu tetap berjalan sebagai rest, lalu over-rest. Kembali ke sesi saat rest belum habis (hanya mengintip) tidak menghentikannya.
  - **Laporan waktu** (v1.2.0, ringkasan sesi + detail riwayat): waktu bersih = total - jeda - rest - over-rest; cardio = menit treadmill, training = sisanya; rasio "2 : 1".
  - **Live Update** (pemilik 2026-12-28, "ala dynamic island"): notifikasi hitung mundur itu `ongoing` + `requestPromotedOngoing` (izin `POST_PROMOTED_NOTIFICATIONS`), jadi di Android 16+ tampil sebagai chip/island bawaan HP; di versi lama tetap notifikasi biasa. Tombol "+30 s" dan "Skip rest" bekerja tanpa membuka app (ditangani `RestService`, app diberi tahu lewat channel).
  - **Dynamic Bar XOS** (v1.2.0.1, Infinix/Tecno/itel): hanya menerima Live Update dengan `BigTextStyle`, `ProgressStyle`, atau `CallStyle`, dan hanya menampilkan teks (`shortCriticalText`, judul), tanpa chronometer. Karena itu `RestService` mengirim teks baru tiap detik, dan selama rest berjalan alarm jam tiap 5 detik mencegah XOS membekukan app (jatahnya 5 detik per alarm).
- **Update di dalam app** (pemilik 2026-12-28, v1.1.0): saat app dibuka (pembukaan pertama setiap tanggal) app membaca GitHub Releases terbaru. Versi lebih baru → popup di Today saja, tidak pernah di tengah latihan: "Update available", isi rilis, "Later" (diingatkan lagi 3 hari kemudian) / "Update now". APK diunduh di app, ukuran + SHA-256 dicek, lalu installer Android dibuka. Cek manual: Settings → App → "Check for updates". Syarat rilis: tag `vX.Y.Z`, file `gym-tracker.apk`, kunci rilis yang sama, `versionCode` naik. **Update kecil** (pemilik 2026-12-28, v1.1.2): release boleh melampirkan `update-from-X.Y.Z.patch` (format bsdiff, dibuat `rust/examples/make_patch.rs`); app merakit APK baru dari APK terpasang + patch di Rust, mengecek SHA-256, lalu membuka installer. Patch tidak cocok → APK penuh ditawarkan. Kode: `lib/data/app_updates.dart`, `lib/features/update/`, `rust/src/patch.rs`.
- Semua data tersimpan segera setelah tiap set dicatat (tidak ada tombol "simpan" global).
- Indikator sinkron kecil di app bar (bagian 2.2).
- Input angka menerima koma maupun titik, dan ditampilkan dengan titik desimal + koma ribuan (`lib/domain/format.dart`, tanpa `intl`). Tanggal: "Thu, Dec 24", "December 24", "Thursday, December 24, 2026"; jam 24 jam "08:05". Jamak lewat `plural()` ("1 set", "3 sets").
- **Bahasa UI Inggris** (2026-12-24): semua teks di layar, notifikasi, alasan Rust, dan katalog (nama + catatan gerakan, spec 4.2) berbahasa Inggris. Teks yang dikutip dalam bahasa Indonesia di bagian 7 ditulis sebelum keputusan ini; di app sudah memakai padanan Inggrisnya (misal "Mulai latihan" → "Start workout", "Hari ini treadmill saja" → "Just treadmill today", "Tambah gerakan" → "Add exercise", "Tanggal lain" → "Other date"). Tab: Today, History, Weight, Catalog.
- Jangan menampilkan saran medis. Teks bantuan cukup soal teknik dan progresi.

## 9. Standar portofolio

- Repo GitHub publik dengan riwayat commit yang rapi (Conventional Commits, satu fitur per commit/PR).
- `README.md`: deskripsi singkat, screenshot/GIF, diagram arsitektur (Flutter ↔ Rust ↔ Firestore), alasan pemilihan stack, cara build, dan status CI.
- `docs/architecture.md`: pembagian lapisan (2.1), alur offline (2.2), model data (5).
- CI GitHub Actions: `cargo fmt --check`, `cargo clippy -D warnings`, `cargo test`, `flutter analyze`, `flutter test`.
- Tes: unit test Rust (bagian 6), widget test untuk layar Sesi Latihan, satu integration test alur sesi penuh dengan Firebase Emulator.
- Rilis APK di GitHub Releases.
- Kode hasil generate (`flutter_rust_bridge`, `firebase_options.dart`) diberi tanda jelas dan tidak diedit manual.
- Sebelum repo dipublikasikan, periksa foto alat: pastikan tidak ada wajah orang atau info pribadi.

### Struktur folder (target)

```
lib/
  main.dart
  app/            -- router, tema, provider global
  features/       -- auth, today, session, history, progress, catalog, body_weight, settings
  data/           -- repository Firestore, loader asset katalog
  domain/         -- model Dart
  src/rust/       -- hasil generate flutter_rust_bridge (jangan diedit)
rust/             -- crate gym_core
  src/api/        -- fungsi yang diekspos ke Dart
  src/progression.rs, stats.rs, backup.rs, ...
assets/seed/, assets/exercises/, assets/equipment_art/, assets/equipment/
tools/illustrations/  -- generator ilustrasi (Node, gaya rounded)
design/illustrations/ -- output SVG + preview PNG per gaya
test/, integration_test/
firestore.rules, firestore.indexes.json, firebase.json
docs/
.github/workflows/ci.yml
```

## 10. Milestone

0. **M0: Fondasi.** Setup toolchain, `git init`, scaffold Flutter + template flutter_rust_bridge, `flutterfire configure`, fungsi Rust `hello()` tampil di layar, app jalan di HP Android, CI hijau. Verifikasi masalah path berspasi.
1. **M1: Auth + Katalog.** Google Sign-In, seed `program_days` ke Firestore saat login pertama, asset katalog + gambar alat + gambar gerakan + foto, layar Katalog dengan pencarian (bisa offline). Ilustrasi minimal untuk semua gerakan di program (bagian 3). Sisanya boleh placeholder dulu.
   - Paralel dengan M1-M5: lengkapi ilustrasi sampai 69 gerakan (70 sejak Leg Curl), per kelompok alat.
2. **M2: Rust core.** Implementasi bagian 6 lengkap dengan tes. Belum perlu UI, cukup diekspos ke Dart dan dipanggil dari satu tes Dart.
3. **M3: Latihan.** Layar Hari Ini dan Sesi Latihan, pencatatan set, auto-fill, timer rest + notifikasi, saran progresi, indikator sinkron. Uji dalam mode pesawat.
4. **M4: Log lain.** Treadmill, Berat Badan, Riwayat. (Selesai 2026-12-24 di lokal: Riwayat + detail, Berat Badan + `weight_trend`, variasi treadmill, "Hari ini treadmill saja". Revisi review pemilik: Leg Day + rotasi 4 tipe, Full Body 7 gerakan, ikon siluet otot, "Tambah gerakan", tab Weight + grafik + "Tanggal lain". Belum di-push atas permintaan pemilik.)
5. **M5: Progres + Pengaturan.** Grafik, edit program, pengaturan beban, export/import JSON. (Kode selesai 2026-12-28, termasuk protein/air, pengingat, rekor, lencana.)
6. **M6: Polish portofolio.** Rules + emulator test, integration test, README, screenshot, diagram, rilis APK.
7. **M7 (opsional):** Fase 2.

Setelah tiap milestone: jalankan app, tulis ringkasan singkat apa yang berubah, dan jangan lanjut ke milestone berikutnya tanpa persetujuan.

## 11. Kriteria selesai (MVP)

- Setelah login sekali, satu sesi penuh (Senin) bisa diselesaikan dalam **mode pesawat** dengan timer rest bekerja. Saat online kembali, data muncul di Firebase Console.
- Beban terakhir muncul otomatis di sesi berikutnya.
- Hapus dan pasang ulang app, lalu login: semua data kembali dari Firestore.
- Katalog menampilkan 16 alat dan 71 gerakan dengan kode yang persis sama seperti bagian 4.
- Export JSON lalu import ke akun kosong memulihkan semua data.
- Program dan kenaikan beban bisa diedit tanpa mengubah kode.
- CI hijau: tes Rust dan Flutter lulus.

## 12. Pertanyaan terbuka

Sudah diputuskan: ilustrasi per gerakan (dibuat generator, gaya rounded), package id `com.gymtracker`, README dalam bahasa Inggris, ukuran plat 2,5 / 5 / 10 / 15 / 20 / 25 kg (boleh dikombinasi). 2026-12-23: 1 plat stack = 5 kg; dumbbell 2,5 / 5 / 7,5 / 10 / 12,5 / 15 / 17,5 / 20 / 25 / 30 kg; nama app **"Gym-Tracker"** dengan logo hijau neon `#CCFF00` + hitam sebagai ikon launcher.

Masih terbuka (pakai default yang bisa diedit sampai dijawab):

- (Belum ada.)

