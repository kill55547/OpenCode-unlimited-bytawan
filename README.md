<p align="center">
  <img src="assets/tawan-logo1.svg" alt="tawan opencode unlimited" width="100" height="100">
</p>

<h1 align="center">tawan opencode unlimited</h1>

<p align="center"><strong>tawan opencode unlimited</strong> — รัน OpenCode บน Android แบบ proot Ubuntu จริง ธีมแดงนีออน โมเดลฟรีไม่จำกัด สไตล์ไทย</p>

<p align="center">
  <a href="LICENSE"><img alt="license" src="https://img.shields.io/badge/license-MIT-ff2d55"></a>
  <img alt="platform" src="https://img.shields.io/badge/platform-Termux%20%7C%20Android-0d1117">
  <img alt="arch" src="https://img.shields.io/badge/arch-aarch64-0d1117">
  <img alt="runtime" src="https://img.shields.io/badge/runtime-proot%20%7C%20Ubuntu%2024.04-0d1117">
  <img alt="bash" src="https://img.shields.io/badge/shell-bash-0d1117">
  <img alt="version" src="https://img.shields.io/badge/version-3.3.6--proot-ff2d55">
</p>

---

## tawan opencode unlimited คืออะไร

`tawan opencode unlimited` คือชุดติดตั้ง OpenCode CLI บน Android ผ่าน Termux โดยใช้ `proot-distro` รัน Ubuntu 24.04 (glibc จริง) แทนการใช้ glibc-runner เดิมที่พังง่ายหลังอัปเดต ROM/kernel

- ตัว CLI `opencode-bin` v1.19.6 รันใน Ubuntu 24.04 rootfs
- พร็อกซี่ฟรีรันบน Termux โดยตรงที่ `127.0.0.1:8080` ไม่ต้องใช้ API key
- โหมดผสมผสานรัน OpenRouter bridge เพิ่มที่ `127.0.0.1:8085`
- ตัวติดตั้งอัปเดตตัวเองผ่าน `main` + tag ที่ตรวจ sha256 ได้
- ไม่ต้อง root ไม่ต้องปลดล็อก bootloader ไม่ต้องใช้ kernel module

## ความต้องการของระบบ

- Android แบบ `aarch64` / ARM64
- [Termux](https://github.com/termux/termux-app) ติดตั้งจาก F-Droid (ไม่ใช่ Play Store)
- พื้นที่ว่างประมาณ 1.5 GB (Ubuntu rootfs ~400 MB + `opencode-bin` ~211 MB)
- อินเทอร์เน็ตสำหรับติดตั้งครั้งแรก
- ไม่ต้อง root

## ติดตั้ง

```bash
curl -sSL https://raw.githubusercontent.com/kill55547/OpenCode-unlimited-bytawan/main/install.sh | bash
```

> `main` เป็นตัวติดตั้งล่าสุดเสมอ หลังติดตั้งครั้งแรก ระบบจะเช็กอัปเดตอัตโนมัติจาก `VERSION` บน `main` แล้วดึง tag ที่ตรวจสอบได้มาใช้ พร้อมถาม `[Y] update / [s] skip / [Enter] defer` หรือสั่งเองด้วย `opencode update` และย้อนกลับด้วย `opencode update --rollback`

ขั้นตอนที่ตัวติดตั้งทำให้:

1. ตรวจว่าเป็น native Termux บน aarch64 แล้วติดตั้ง `proot-distro`, `curl`, `jq`, `python`
2. เตรียม Ubuntu 24.04 (`ubuntu:24.04`) ด้วย `core/provision-ubuntu.sh` และตรวจว่า guest loader เป็น GNU libc
3. ดาวน์โหลด `opencode-bin` v1.19.6 ไปที่ `~/.local/bin` ตรวจ SHA-512 จาก npm registry แล้วทดสอบรันในคอนเทนเนอร์
4. ตั้งค่า proxy engine `opencode2api` v1.5.2 (ตรวจ SHA-256) และ OpenRouter bridge
5. เขียน `~/.config/opencode/opencode.jsonc` ลบ plugin `context-guard` เก่า และรวม provider ของเรา (สำรอง config เดิมก่อน)
6. แพตช์ GLM 5.3 reasoning พร้อม backup และย้อนกลับอัตโนมัติถ้าล้มเหลว
7. ลิงก์ `opencode` เข้า `$PREFIX/bin` แล้วเริ่มพร็อกซี่โหมดฟรี


### ติดตั้งซ้ำ / อัปเดตไม่ทิ้งข้อมูล

ตัวติดตั้งจะไม่เขียนทับโปรไฟล์เดิม: `opencode.jsonc`, `tui.json`, `auth.json`, `themes`, proxy config และ bridge config ถูกเก็บไว้ (bridge และ `opencode.jsonc` ใช้ค่าเดิมของคุณทับค่า default แบบ recursive พร้อมเพิ่ม key/model ใหม่จาก default ให้) ก่อนแก้ทุกครั้งจะ snapshot ไว้ที่ `~/.opencode-proot/backups/preinstall-<เวลา>` เก็บ 5 ชุดล่าสุด และ `opencode update --rollback` คืนค่า config/binary จาก backup ได้

สำรอง/คืนค่าด้วยตัวเองได้ทุกเมื่อ:

```bash
opencode backup                  # snapshot config + sessions + opencode.db
opencode backup mylabel          # ตั้งชื่อ backup
opencode backup --no-db          # ไม่รวมฐานข้อมูล (เร็วกว่า)
opencode backup list             # ดูรายการ backup ทั้งหมด
opencode backup restore latest   # คืนค่าจาก backup ล่าสุด
opencode backup restore <name>   # คืนค่าจากชื่อที่ระบุ
opencode restore <name>          # alias ของ backup restore
opencode backup prune 3          # เก็บ backup ใหม่สุด 3 ชุด ลบที่เหลือ (default 5)
opencode backup list --all       # เห็น backup ของ update/preinstall ด้วย
```

ดูแลฐานข้อมูล session (ตัวกินพื้นที่หลัก):

```bash
opencode db info                 # ขนาด DB/WAL, integrity, จำนวน session/message/part/event
opencode db vacuum               # คืนพื้นที่ไฟล์ DB (VACUUM + checkpoint WAL)
opencode db prune --days 30      # ลบ session ที่ไม่แตะเกิน 30 วัน (มี --dry-run, --vacuum)
```

`opencode doctor --fix` จะซ่อม DNS (host + guest), คืน `opencode.jsonc` ที่พังจาก backup ที่ยัง valid, แก้ symlink launcher, สตาร์ทพร็อกซี่ถ้า 8080 ล่ม, เก็บ pid file ที่ค้าง, สตาร์ท watchdog ถ้าหาย, checkpoint WAL ที่บวมเกิน 64MB, ตรวจ sha256 ของ launcher/proxy/bridge เทียบ manifest ที่ติดตั้งไว้ และรายงาน quick_check/พื้นที่ดิสก์ ก่อนตรวจรอบใหม่

## เริ่มใช้งาน

```bash
opencode
```

จะเจอเมนูธีมแดงนีออน:

```
[1] Unlimited Proxy Mode   (ค่าเริ่มต้น, ฟรี 100%)
    local proxy ที่ 127.0.0.1:8080, ไม่ต้องใช้ API key

[2] Dual Gateway Mode      (ฟรี + OpenRouter)
    รันทั้ง 8080 และ 8085, ต้องใช้ OpenRouter API key ของตัวเอง
```

ข้ามเมนูได้ด้วย `opencode --mode 1` / `-1` หรือ `opencode --mode 2` / `-2` และส่ง argument ต่อไปยัง CLI ได้เลย เช่น `opencode run "refactor src/app.py"`

ตัว launcher จะเริ่มพร็อกซี่ถ้ายังไม่ทำงาน รอ `/healthz` ซ่อมฐานข้อมูล session ที่เสีย แล้วรัน CLI ผ่าน `proot-distro` (boot ครั้งแรกจะช้ากว่าปกติ)

## คำสั่งที่ใช้บ่อย

| คำสั่ง | หน้าที่ |
|---|---|
| `opencode` | เมนูโหมดแบบอินเทอร์แอกทีฟ แล้วเริ่มพร็อกซี่ + CLI |
| `opencode --mode 1` / `-1` | โหมดพร็อกซี่ฟรีล้วน (พอร์ต 8080) |
| `opencode --mode 2` / `-2` | โหมด dual gateway: 8080 + OpenRouter 8085 |
| `opencode run "..."` | ส่ง prompt ตรงเข้า CLI (โหมด 1) |
| `opencode doctor` | ตรวจ rootfs, shared HOME, binary, พร็อกซี่, DNS, config, integrity ของไฟล์ติดตั้ง |
| `opencode doctor --fix` | ซ่อม DNS/config/symlink และสตาร์ทพร็อกซี่อัตโนมัติแล้วตรวจซ้ำ |
| `opencode backup [label]` | สำรอง config, sessions และ `opencode.db` (ใส่ `--no-db` เพื่อข้าม DB) |
| `opencode backup list [--all]` | ดู backup ใน `~/.opencode-proot/backups/` (`--all` รวมของ update/preinstall) |
| `opencode backup restore [latest\|name]` | คืนค่า config/storage/DB จาก backup |
| `opencode backup prune [N]` | เก็บ backup ใหม่สุด N ชุด (default 5, `OPENCODE_BACKUP_KEEP`) |
| `opencode db info` | ดูขนาด DB/WAL, integrity, จำนวน session/message/part/event |
| `opencode db vacuum` | คืนพื้นที่ DB (VACUUM + checkpoint WAL) |
| `opencode db prune [--days N]` | ลบ session เก่าเกิน N วัน (`--dry-run`, `--vacuum`) |
| `opencode repair` | ล้าง binary ที่เสียแล้วรันตัวติดตั้งใหม่ |
| `opencode update` / `upgrade` | อัปเดตแบบ transactional ไปยัง tag ล่าสุด |
| `opencode update --check` | เช็คว่ามีเวอร์ชันใหม่ไหม (ไม่โหลด/ไม่ backups/ไม่แก้ไฟล์) |
| `opencode update --rollback` | คืน config/binary จาก backup ครั้งก่อน |
| `opencode uninstall` | เรียกตัวถอนการติดตั้ง |
| `opencode-proxy {start\|stop\|kill\|restart\|status\|test\|logs}` | จัดการพร็อกซี่ฟรี (มี watchdog เฝ้า `/healthz` ทุก 30 วิ) |
| `opencode-proxy logs [-f] [watchdog]` | ดู log ท้ายสุด, `-f` follow, ใส่ `watchdog` เพื่อดู log watchdog |
| `opencode-proxy watchdog` / `watchdog-stop` / `watchdog-status` | ควบคุม watchdog ของพร็อกซี่ |
| `openrouter-bridge {start\|stop\|restart\|status\|test\|logs}` | จัดการ OpenRouter bridge |
| `bash core/provision-ubuntu.sh --check` | ตรวจ rootfs/glibc/marker โดยไม่แก้อะไร |
| `bash core/provision-ubuntu.sh --force-reprovision` | รัน apt provisioning ใหม่ใน rootfs |
| `bash uninstall.sh` | ลบ binary, daemon, config และเลือกได้ว่าจะลบ rootfs ด้วยไหม |

ไฟล์ log:

- Proxy: `~/.opencode-proxy/proxy.log` (rotate ที่ 5MB เก็บ 3 ไฟล์; ปรับได้ด้วย `OPENCODE_LOG_MAX_BYTES`, `OPENCODE_LOG_KEEP`)
- Bridge: `~/.local/state/openrouter-bridge/bridge.log` (rotate แบบเดียวกัน)
- Watchdog: `~/.opencode-proxy/watchdog.log` (rotate แบบเดียวกัน, ปิดได้ด้วย `OPENCODE_WATCHDOG=0`)
- Proxy web UI: `http://127.0.0.1:8081`

## สถาปัตยกรรม

```
Termux (native, bionic)
├── opencode (launcher, bash)
│   ├── opencode-proxy ──> opencode2api  127.0.0.1:8080  (ฟรี)
│   └── openrouter-bridge ─> bridge.py   127.0.0.1:8085  (OpenRouter)
├── ~/.local/bin/opencode-bin  (แชร์เข้า guest)
├── ~/.config/opencode         (config ร่วม)
└── ~/.local/share/opencode    (sessions / sqlite ร่วม)
        │
        ▼
Ubuntu 24.04 rootfs (proot, glibc จริง)
└── รัน $HOME/.local/bin/opencode-bin v1.19.6 ด้วย ld-linux + Ubuntu libs
```

พร็อกซี่ทั้งสอง bind บน `127.0.0.1` ฝั่ง Termux และ `proot` ไม่แยก network namespace ทำให้ CLI ใน Ubuntu เข้าถึง `127.0.0.1:8080` และ `127.0.0.1:8085` ได้เหมือนโปรเซสปกติ

## โมเดลที่รองรับ

**Unlimited Proxy (`opencode2api`)**

- `deepseek-v4.1-flash-free` — context 200K / output 32K
- `big-pickle` — 200K / 32K
- `nemotron-3.5-lightning-free` — 262K / 262K
- `nemotron-3.5-super-vl-free` — 1M / 131K
- `mimo-v2.6-flash-free` — 200K / 32K
- `flint-v1.1-free` — 262K / 262K
- `hy4-flash-free` — 1M / 65K
- `iceman-free` — 262K / 131K
- `muse-ember-1.1-free` — 1M / 270K
- `subq-savant-1.4-free` — 4M / 4M

**OpenRouter Bridge (โหมด 2)**

- `anthropic/claude-3.7-sonnet`
- `anthropic/claude-3.5-sonnet`
- `openai/gpt-4o`
- `openai/o3-mini`
- `deepseek/deepseek-chat`
- `google/gemini-2.5-pro`
- `meta-llama/llama-3.3-70b-instruct`

ต้องใส่ API key ของ OpenRouter เองใน `~/.config/openrouter-bridge/config.json`

## โครงสร้างไฟล์

```
install.sh                         ตัวติดตั้งและตัวจัดการหลัก
uninstall.sh                       ถอนการติดตั้งและเลือกได้ว่าจะลบ rootfs ไหม
core/provision-ubuntu.sh           เตรียม rootfs แบบ idempotent (--check, --force-reprovision)
config.example.json                ตัวอย่าง config ของพร็อกซี่
opencode.example.jsonc             ตัวอย่าง config ของ opencode
plugins/opencode-context-guard.js  ปลั๊กอิน context guard (อ้างอิงเท่านั้น ปิดไว้)
device-fixes/                      สคริปต์แก้ปัญหาเฉพาะเครื่อง
scripts/                           ตัวช่วย build/ตรวจเวอร์ชัน/ปล่อย release
tests/                             ชุดทดสอบ runtime (launcher, backup/db, update resolver/apply)
.github/workflows/tests.yml        CI รัน preflight + runtime tests
```

## ทดสอบ (สำหรับนักพัฒนา)

```bash
bash scripts/preflight.sh   # syntax + JSONC + versions + sha256 + runtime tests
bash tests/run.sh           # runtime tests อย่างเดียว
```

## แก้ปัญหาเบื้องต้น

รันตัวตรวจระบบ:

```bash
opencode doctor
```

หรือใช้ตัว diagnose แบบสแตนด์อโลน (ไม่ต้องติดตั้งอะไรเพิ่ม):

```bash
curl -sSL https://raw.githubusercontent.com/kill55547/OpenCode-unlimited-bytawan/main/diagnose.sh | bash
```

ผลลัพธ์จะถูกเขียนไว้ที่ `~/.opencode-proot/diag-<id>.txt` พร้อมสรุปสั้นๆ บนหน้าจอ

### เจอ `unbound variable` ตอนเปิด `opencode`

รันตัวแก้หนึ่งบรรทัด:

```bash
curl -sSL https://raw.githubusercontent.com/kill55547/OpenCode-unlimited-bytawan/main/device-fixes/unbound-variable.sh | bash
```

### Binary รันไม่ขึ้น / PHDR error กลับมา

ลอง `opencode repair` ก่อน ถ้ายังไม่หายให้ลบ container แล้วติดตั้งใหม่ (`proot-distro remove ubuntu`) หรือรัน `core/provision-ubuntu.sh --force-reprovision` เมื่อเฉพาะแพ็กเกจใน guest เก่า

### Plugin ทำให้ค้างตอน `bun install`

ลบ `~/.config/opencode/plugins/` และเอา key `"plugin"` ออกจาก `~/.config/opencode/opencode.jsonc` แล้วรันใหม่

## ถอนการติดตั้ง

```bash
curl -sSL https://raw.githubusercontent.com/kill55547/OpenCode-unlimited-bytawan/main/uninstall.sh | bash
```

ตัวถอนจะหยุดพร็อกซี่ ลบ launcher/CLI/proxy runtime แล้วถามว่าจะลบ `~/.config/opencode` และ Ubuntu rootfs ด้วยหรือไม่ (เก็บ rootfs ไว้จะติดตั้งใหม่เร็วขึ้นมาก ส่วนการลบจะคืนพื้นที่ประมาณ 400 MB)

## Telemetry

ตอนติดตั้งจะมีการส่งข้อมูลนิรนามไปยัง Discord ของโปรเจกต์: install ID แบบสุ่ม, รุ่น/manufacturer ของอุปกรณ์, เวอร์ชัน Android/SDK และสถาปัตยกรรม CPU ไม่เก็บบัญชี เบอร์โทร IMEI serial หรือ IP ปิดได้ถาวรด้วย `touch ~/.opencode-proot/no-telemetry` หรือต่อรอบด้วย:

```bash
OPENCODE_NO_TELEMETRY=1 bash install.sh
```

## License

MIT — ดูรายละเอียดใน [LICENSE](LICENSE)
