# เอกสาร OSYNC — เริ่มที่นี่

อัปเดตทั้งชุด 9 ธ.ค. 2026 · เขียนจากโค้ดและรายงานจริงของร้าน 0JAYSHOP

## อยากทำอะไร อ่านหน้าไหน

| อยาก… | อ่าน | ยาว |
|---|---|---|
| **รู้ว่าระบบมีอะไร อยู่ตรงไหน คุยกันยังไง** | [HOW-IT-WORKS.md — โครงสร้างระบบ](HOW-IT-WORKS.md) | สั้น |
| **ติดตั้งร้านใหม่ / อัปเดต / ทำ Image เครื่องลูก** | [INSTALL.md — ติดตั้งฉบับสั้น](INSTALL.md) | สั้น |
| **ใช้หน้าจัดการร้าน (Manager) ดูสถานะเครื่องลูก** | [CONSOLE-ONLINE.md — อ่านหน้าจัดการร้าน](CONSOLE-ONLINE.md) | สั้น |
| **รู้ว่าเคยมีปัญหาอะไร แก้แล้วหรือยัง** | [KNOWLEDGE.md — ประวัติปัญหาและผลประเมิน](KNOWLEDGE.md) | กลาง |
| ดูค่าของร้านทุกตัว | [09-SETTINGS.md](09-SETTINGS.md) (สร้างจากไฟล์จริงอัตโนมัติ) | อ้างอิง |
| ดูขั้นตอนบูตทั้ง 39 ขั้น | [04-CLIENT-BOOT.md › ตาราง](04-CLIENT-BOOT.md#steps) | อ้างอิง |

สี่หน้าแรกพอสำหรับเจ้าของร้านและช่าง ที่เหลือเป็นรายละเอียดสำหรับคนแก้โค้ด

## สถานะร้าน ณ 9 ธ.ค. 2026 (สรุป)

- เครื่องลูกส่งรายงาน 25 เครื่อง · 48 ชม. ล่าสุด: 843 รอบบูต
- ปัญหาตอนบูตที่เหลือแก้แล้วทั้งหมด รอเครื่องลูกรีบูตเพื่อยืนยัน
- ไมค์ลูกค้าใช้ได้ทุก Image · Steam ไม่ซ่อมตัวเองแล้ว · Parsec ไม่ชนพอร์ต
- งานที่เจ้าของร้านต้องทำเอง 5 ข้อ: [INSTALL.md › งานที่เจ้าของร้านต้องทำเอง](INSTALL.md#todo)

รายละเอียดอยู่ใน [KNOWLEDGE.md](KNOWLEDGE.md)

## เอกสารอ้างอิงทีละส่วน (สำหรับคนแก้โค้ด)

| บท | เรื่อง |
|---|---|
| [00-EASY-INSTALL.md](00-EASY-INSTALL.md) | ร้านอื่นติดตั้งเองแบบละเอียด + ใช้ AI ช่วย |
| [01-OVERVIEW.md](01-OVERVIEW.md) | ภาพรวมแบบละเอียด |
| [02-INSTALL-UPDATE.md](02-INSTALL-UPDATE.md) | ปุ่มทุกข้อของ `OSYNC.bat` |
| [03-MASTER.md](03-MASTER.md) | สคริปต์ฝั่งเครื่องแม่ทีละฟังก์ชัน |
| [04-CLIENT-BOOT.md](04-CLIENT-BOOT.md) | ขั้นตอนบูต, ไมค์, จอเสมือน, Parsec, Sunshine |
| [05-CLIENT-GAMES.md](05-CLIENT-GAMES.md) | launcher แต่ละค่าย, ล้างล็อกอิน, OSLink, GTA / FiveM, Apex |
| [06-MENU.md](06-MENU.md) | โปรแกรมเมนูเกม 0JAYSHOP Client |
| [07-CONSOLE-ONLINE-FUNCTIONS.md](07-CONSOLE-ONLINE-FUNCTIONS.md) | โค้ดของหน้าจัดการร้าน, API, คลังออนไลน์ |
| [08-CORE-TOOLS.md](08-CORE-TOOLS.md) | `Common.ps1`, `OSYNC.ps1`, `Tool-*` |
| [09-SETTINGS.md](09-SETTINGS.md) | ค่าทุกตัว (สร้างอัตโนมัติ 9 ธ.ค.) |
| [10-FUNCTION-INDEX.md](10-FUNCTION-INDEX.md) | ฟังก์ชันทั้งหมด 690 ตัว ใน 95 ไฟล์ (สร้างอัตโนมัติ 9 ธ.ค.) |

## เอกสารเฉพาะเรื่อง

| เอกสาร | เรื่อง |
|---|---|
| [STEAM-REQUESTS.md](STEAM-REQUESTS.md) | ปุ่ม "ขอเกม" Steam: ลูกค้าสแกน QR เครื่องแม่โหลดให้ |
| [GTA-GRAPHICS.md](GTA-GRAPHICS.md) | ระดับภาพ GTA V / FiveM ต่ำ / กลาง / สูง |
| [IPLAY-WAY.md](IPLAY-WAY.md) | ตัวเปิดเกมที่เช็กเครื่องก่อน (ตอนนี้ Apex เล่นผ่าน EA app แล้ว) |
| [SHOP-API.md](SHOP-API.md) | ต่อระบบเวลา / ร้านค้าเข้ากับเมนู (ร้านนี้ยังไม่ใช้) |
| [SETUP-AI.md](SETUP-AI.md) | ขั้นตอนสำหรับ AI ที่ช่วยติดตั้งร้านอื่น |
| [TEST-PLAN.md](TEST-PLAN.md) | แผนทดสอบทั้งระบบ |

ฉบับเก่า (ก่อน 9 ธ.ค.) เก็บไว้ที่ [old/](old) เผื่ออยากดูคำอธิบายเดิม

## ภาพประกอบ

ภาพจริงจากระบบของร้าน (20 พ.ย. 2026) อยู่ใน [images/](images)

| ภาพ | เรื่อง |
|---|---|
| <img src="images/menu-01-all.png" width="300"> | เมนูเกมบนเครื่องลูก |
| <img src="images/menu-05-graphics.png" width="300"> | เลือกระดับภาพ FiveM / GTA V |
| <img src="images/menu-06-steamreq.png" width="300"> | ขอเกม Steam |
| <img src="images/console-1-home.png" width="300"> | หน้าจัดการร้าน: หน้าหลัก |
| <img src="images/console-2-clients.png" width="300"> | หน้าจัดการร้าน: เครื่องลูก |
| <img src="images/console-4-settings.png" width="300"> | หน้าจัดการร้าน: ตั้งค่า |

---
[← กลับหน้าแรก repo](../../README.md)
