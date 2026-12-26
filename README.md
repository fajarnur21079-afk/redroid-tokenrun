# redroid-tokenrun (GitHub Actions)

Menjalankan **Redroid** (Android-in-Docker) di runner GitHub Actions, otomatis:

1. Gabung ke **Tailscale** → ADB/scrcpy bisa connect dari mana saja di tailnet Anda.
2. Memasang **WARP (wgcf)** khusus subnet docker → menembus blokir API TokenRun (403 datacenter IP).
3. Install aplikasi: `tokenrun`, `whatsapp`, `solflare` (bisa diganti lewat input).
4. **Keep-alive** sampai ~355 menit (batas job GitHub Actions 6 jam).

## Cara pakai

- **Manual:** Actions → `redroid-tokenrun` → *Run workflow* (isi `duration_minutes` & `install_apps`).
- **Otomatis:** cron tiap 6 jam (bisa dihapus dari `on.schedule`).
- Setelah job jalan, buka **Summary** run untuk melihat:
  - `adb connect <tailscale-ip>:5555`
  - `scrcpy --tcpip=<tailscale-ip>:5555`

## Secrets / Variables yang dibutuhkan

| Nama | Tipe | Isi |
|---|---|---|
| `TAILSCALE_AUTHKEY` | secret | auth key Tailscale (**reusable** disarankan) |
| `REDROID_IMAGE` | variable | image docker, mis. `ghcr.io/USER/redroid-gapps-16:latest` |

## Batasan penting

- **Data hilang setiap run** (runner ephemeral): WhatsApp harus scan QR ulang; Solflare import wallet ulang; TokenRun connect ulang.
- **Maks 6 jam per job** — cron dipakai untuk menyambung ulang.
- Runner 2–4 vCPU: Android + GApps jalan, tapi berat untuk game.
- **PERINGATAN ToS**: GitHub Actions bukan untuk menjalankan aplikasi penghasil kripto secara terus-menerus. Pemakaian seperti ini berisiko **akun GitHub Anda ditangguhkan**. Untuk operasi 24/7 gunakan **self-hosted runner** (mesin sendiri) dengan workflow yang sama (ganti `runs-on: self-hosted`), atau server sendiri.

## Alternatif self-hosted

Ubah:

```yaml
runs-on: ubuntu-latest     →     runs-on: [self-hosted, linux]
```

Sisanya sama (modul binder dll. di-skip otomatis lewat `|| true` bila tak diperlukan).
