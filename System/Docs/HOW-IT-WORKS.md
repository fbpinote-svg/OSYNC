# โครงสร้างระบบ OSYNC (ฉบับใหม่ 9 ธ.ค. 2026)

หน้านี้แทน "OSYNC ทำงานยังไง" ฉบับเดิม (ฉบับเดิมอยู่ที่ [old/HOW-IT-WORKS-2026-11.md](old/HOW-IT-WORKS-2026-11.md))

อ่านหน้านี้เพื่อรู้ว่า **อะไรอยู่ตรงไหน ทำงานตอนไหน และคุยกันยังไง** ส่วนรายละเอียดทีละฟังก์ชันอยู่ในบท 03-08

---

## 1. ภาพใหญ่

```mermaid
flowchart TB
  subgraph M["เครื่องแม่ (ไดรฟ์เกม H:\OSYNC)"]
    W["ตัวเฝ้า Master-Watch<br/>เกมเปลี่ยน → อัปเดตรายการ"]
    U["Master-Update<br/>รายการเกม + ข้อมูล launcher"]
    C["หน้าจัดการร้าน<br/>localhost:4666"]
    R["รับรายงานเครื่องลูก<br/>พอร์ต 4670"]
    F["รับไฟล์เซิร์ฟ FiveM<br/>พอร์ต 4671"]
    O["ล็อกอิน OSLink<br/>พอร์ต 4669"]
    H["ฮับคลังออนไลน์<br/>พอร์ต 4667"]
    W --> U
  end
  subgraph K["เครื่องลูก KORIxx (diskless)"]
    B["งาน OSYNC-Client-Boot<br/>ทุกครั้งที่บูต"]
    I["Client-Install -Boot<br/>39 ขั้น"]
    G["เมนูเกม 0JAYSHOP"]
    S["Sunshine / Parsec / StarDesk<br/>ลูกค้ารีโมตเข้ามา"]
    B --> I --> G
  end
  U -- "ไดรฟ์เกม (อ่านอย่างเดียว)" --> I
  I -- "รายงานบูต + log Sunshine" --> R
  I -- "ไฟล์เซิร์ฟ FiveM ใหม่" --> F
  I -- "ล็อกอินของเครื่องนี้" --> O
  R --> C
```

- **เครื่องแม่** มีเกม, launcher และ OSYNC อยู่บนไดรฟ์เกม ลงหรืออัปเดตทุกอย่างที่นี่ที่เดียว
- **เครื่องลูก** อ่านไดรฟ์เกมเดียวกันผ่านโปรแกรม diskless อะไรที่เครื่องลูกเขียนลงไดรฟ์เกมจะหายตอนรีบูต
- ทุกครั้งที่บูต เครื่องลูกตั้งค่าตัวเองให้พร้อม (39 ขั้น) แล้วส่งรายงานกลับมาให้หน้าจัดการร้าน

---

## 2. โฟลเดอร์

```
H:\OSYNC\
├─ OSYNC.bat              ปุ่มเดียว: เครื่องแม่ = เมนู, เครื่องลูก = ติดตั้งเลย
├─ EASY-INSTALL.bat       ติดตั้งร้านใหม่จาก zip ของ GitHub
├─ Clear-Logins.bat       ล้างล็อกอินเกมด้วยมือ
├─ Settings\              ค่าของร้าน (แก้ได้)
│   ├─ settings.txt          ค่าหลักทุกตัว → 09-SETTINGS.md
│   ├─ extra-games.json      การ์ดที่เพิ่ม / เปลี่ยนชื่อ / ซ่อน
│   ├─ game-start.json       เกมที่เปิดผ่านตัวเปิดเกม (FiveM, Apex)
│   └─ gta5_settings*.xml    กราฟิก GTA V / FiveM (ต่ำ / กลาง / สูง)
├─ Menu\                  เมนูเกม 0JAYSHOP
│   ├─ config.json           ชื่อร้าน, ระบบเวลา / ร้านค้า
│   ├─ data\games.json       รายการเกม (เครื่องแม่เขียนให้)
│   ├─ source\ tools\        ซอร์สของเมนู
│   └─ app\                  โปรแกรมที่ build แล้ว (ไม่ขึ้น git)
├─ Launchers\             Steam, EA, Riot, Epic, Rockstar ... (ไม่ขึ้น git)
├─ GAME\                  โฟลเดอร์เกม (ไม่ขึ้น git)
├─ Tools\                 ตัวติดตั้งของคนอื่น: Sunshine0J, Parsec, WO Mic, VB-CABLE, StarDesk ... (ไม่ขึ้น git)
└─ System\                ระบบของเรา
    ├─ Scripts\              สคริปต์ทั้งหมด (74 ไฟล์)
    ├─ Client\               ตัวเรียกเล็ก ๆ (.vbs) ที่การ์ดเมนูและงานตอนล็อกอินใช้
    ├─ Console\              หน้าจัดการร้าน (index.html + OSYNC-Console.exe)
    ├─ Data\                 ข้อมูลที่เครื่องแม่ทำให้เครื่องลูก (Riot, EA, Epic, OSLink ...) (ไม่ขึ้น git)
    ├─ Docs\                 เอกสาร (หน้านี้)
    ├─ Tests\                ตัวทดสอบ
    ├─ Dist\                 ไฟล์สำหรับทำ OSYNC-Setup.exe
    └─ Backup\               สำเนาไฟล์ก่อนแก้ (ไม่ขึ้น git)
```

ข้อมูลที่ **ไม่ได้อยู่บนไดรฟ์เกม** (อยู่บนเครื่องแม่):

| ที่อยู่ | มีอะไร |
|---|---|
| `C:\ProgramData\OSYNC\ClientReports\` | รายงานบูตของเครื่องลูก (`<ip>-<เวลา>.txt`) |
| `C:\ProgramData\OSYNC\ClientReports\Sunshine\` | log สตรีมของเครื่องลูก |
| `C:\ProgramData\OSYNC\SteamQueue\` | งานขอเกม Steam |

บนเครื่องลูก log อยู่ที่ `C:\Users\Public\OSYNC-*.log` (เช่น `OSYNC-Boot-Setup.log`, `OSYNC-GameStart.log`)

---

## 3. สคริปต์แบ่งตามหน้าที่

| ชื่อขึ้นต้น | ทำงานที่ | หน้าที่ | บท |
|---|---|---|---|
| `Master-*` | เครื่องแม่ | อัปเดตรายการเกม, ทำสำเนาข้อมูล launcher, ตัวเฝ้า, ระบบรับข้อมูลจากเครื่องลูก | [03](03-MASTER.md) |
| `Client-Install.ps1` | เครื่องลูก | ตัวหลักตอนบูต เรียกขั้นทั้ง 39 ขั้น | [04](04-CLIENT-BOOT.md) |
| `Client-*` (อื่น ๆ) | เครื่องลูก | งานย่อยแต่ละเรื่อง: ไมค์, Sunshine, Parsec, EA, Steam, OSLink, FiveM ... | [04](04-CLIENT-BOOT.md), [05](05-CLIENT-GAMES.md) |
| `Console-Server`, `Hub-Server`, `Online-*` | เครื่องแม่ | หน้าจัดการร้าน, คลังเกมระหว่างสาขา | [07](07-CONSOLE-ONLINE-FUNCTIONS.md) |
| `Tool-*`, `Setup-*` | เครื่องแม่ | เครื่องมือใน `OSYNC.bat` > 7, ตัวติดตั้ง | [08](08-CORE-TOOLS.md) |
| `Common.ps1`, `Http-Lib.ps1`, `*-Lib.ps1` | ทั้งสองฝั่ง | ฟังก์ชันกลาง (อ่านค่า, หาไดรฟ์, หาเกม ...) | [08](08-CORE-TOOLS.md) |

---

## 4. งานที่รันเองและพอร์ต

### เครื่องแม่

| งาน (Task Scheduler) | สคริปต์ | พอร์ต | ติดตั้งด้วย |
|---|---|---|---|
| `OSYNC-Master-Watch` | `Master-Watch.ps1` | — | `OSYNC.bat` > 2 |
| `OSYNC-Console` | `Console-Server.ps1` | 4666 (เฉพาะเครื่องนี้) | `Console-Server.ps1 -Register` |
| `OSYNC-ClientReports` | `Master-ClientReports.ps1` | 4670 | `-Install` (ผู้ดูแล) |
| `OSYNC-FiveMShare` | `Master-FiveMShare.ps1` | 4671 | `-Install` (ผู้ดูแล) |
| `OSYNC-OslinkLogins` | `Master-OslinkLogins.ps1` | 4669 | `-Install` (ผู้ดูแล) |
| `OSYNC-Hub` | `Hub-Server.ps1` | 4667 | หน้าจัดการร้าน > ขั้นสูง |
| `osync-steamqueue` | `Master-SteamQueue.ps1` | — | ตัวรับรายงานเปิดให้เองเมื่อมีคนขอเกม |

### เครื่องลูก

| งาน | ทำงานตอน | หน้าที่ |
|---|---|---|
| `OSYNC-Client-Boot` | บูต (SYSTEM) | `Client-Install.ps1 -Boot` ทั้ง 39 ขั้น |
| `OSYNC-OslinkStart`, `OSYNC-OslinkHelper` | ล็อกอิน | OSLink เข้าถาด + ล็อกอินของเครื่องนี้ |
| `OSYNC-StarDeskStart` | ล็อกอิน | เปิด StarDesk |
| `OSYNC-PopupGuard`, `OSYNC-ResumeOff` | ล็อกอิน | ปิดป๊อปอัป Windows Resume |
| `OSYNC-SunshineFull` | ล็อกอิน | Sunshine แบบเต็ม (ปิดอยู่) |

พอร์ตรีโมตของลูกค้า (แยกตามเครื่อง ไม่ชนกัน):

| โปรแกรม | สูตร | KORI18 |
|---|---|---|
| Sunshine 0JAYSHOP | 20000 + n × 100 (หน้าเว็บ = +1) | 21800 |
| Parsec (เครื่องที่เป็นโฮสต์) | `ParsecPortBase` + n × 100 | 11800 |

---

## 5. ข้อมูลไหลยังไง

### ลงเกมใหม่ที่เครื่องแม่

1. ตัวเฝ้าเห็นว่าโฟลเดอร์เกม / launcher เปลี่ยน รอให้นิ่ง 2 นาที
2. รัน `Master-Update.ps1`:
   1. Riot — ข้อมูลการติดตั้ง VALORANT / LoL / TFT
   2. EA — registry ของ EA app + เกม
   3. Epic
   4. EasyAntiCheat — รายการเกมที่ใช้
   5. Battle.net Update Agent
   6. รายการเกมของเมนู (`Menu\data\games.json`)
   7. FiveM / RedM ชี้ไปที่เกมหลัก
   8. OSLink — ไฟล์ที่เครื่องลูกไว้ใจได้
3. เครื่องลูกเห็นเกมใหม่ **หลังรีบูต** (เครื่องที่เปิดอยู่ใช้รายการของรอบบูตนั้นต่อ — ขั้น 0d)

### เครื่องลูกบูต

ขั้นทั้ง 39 ขั้นแบ่งเป็นกลุ่ม (ลำดับจริงและค่าที่เปิด / ปิดอยู่ใน [04-CLIENT-BOOT.md](04-CLIENT-BOOT.md#steps)):

| กลุ่ม | ขั้น | ทำไมอยู่ตรงนี้ |
|---|---|---|
| ต้องเสร็จก่อนลูกค้าเปิดอะไร | 0a, 0d, 1q, 1r, 1ga | กัน Steam ซ่อมตัวเอง, กันพอร์ต Parsec ชน |
| สตรีม | 0, 0c | Sunshine พร้อมตั้งแต่หน้าล็อกอิน |
| ความปลอดภัยและหน้าจอ | 1b-1e, 1i, 1z, 8 | ลูกค้าปิดเครื่องเองไม่ได้, ล้างล็อกอินคนก่อน, ป๊อปอัป |
| เกมเฉพาะ | 0b, 1, 1c, 1h, 1y, 1t, 1u, 1v, 2, 3, 4, 6, 9 | FiveM, Riot, Roblox, GTA, Steam, EA, EAC |
| OSLink | 1l, 1j, 1k, 1m | ไดรเวอร์, MAC, ล็อกอินของเครื่อง |
| โปรแกรมที่ลงเมื่อยังไม่มี | 1f, 1g, 1x, 1o, 1p, 1s, 1w | ไมค์, Parsec, StarDesk, Runtime, จอเสมือน, WinRAR, BlueStacks |
| ทำ Image เท่านั้น | 5, 7 | ทางลัดเมนู, สร้างงานบูต |

จบแล้วส่งรายงานไปที่เครื่องแม่ (พอร์ต 4670) และเก็บ log Sunshine ต่ออีก 24 ชั่วโมง

### ลูกค้ากดการ์ดเกม

- การ์ดทั่วไป: เมนูรันคำสั่งของการ์ดตรง ๆ
- การ์ดใน `Settings\game-start.json` (FiveM, Apex): ผ่าน `GameStart.vbs` → `Client-GameStart.ps1`
  - ปิดตัวเกมที่ค้างจากรอบก่อน
  - ตรวจความพร้อม (เช่น ตั้งเสียงพูด FiveM)
  - แล้วเปิดเกมด้วยคำสั่งเดิม (`direct` ใน games.json)

---

## 6. กฎที่ระบบยึด

- แตะเฉพาะของที่ OSYNC ลงเอง (เช่น ไดรเวอร์เสียงแตะได้แค่ WO Mic และ VB-CABLE)
- ทุกขั้นตอนบูตปิดได้จาก `settings.txt` / หน้า **ตั้งค่า** โดยไม่ต้องแก้โค้ด
- ไม่ใส่รหัสผ่าน, token หรือข้อมูลลูกค้าใน repo (repo เป็นสาธารณะ)
- ก่อนแก้ไฟล์ของร้าน เก็บสำเนาไว้ใน `System\Backup\`
