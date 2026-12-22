# Thiết kế hệ thống giao tiếp chuột PS/2 điều khiển con trỏ và hiển thị VGA trên FPGA

Đề tài Thực tập Cơ sở 2 (Học viện Kỹ thuật Mật mã) — triển khai thuần phần cứng số bằng VHDL trên kit **Digilent Arty A7-35T (`XC7A35TICSG324-1L`)** sử dụng **Vivado 2024.1**.

## Chức năng chính
- **Giao tiếp chuột PS/2 hai chiều:** hoạt động theo cơ chế cực máng hở (open-drain), đồng bộ 2 tầng Flip-Flop kết hợp bộ lọc chống nhiễu xung hẹp `320 ns` (8 chu kỳ `25 MHz`) cho cả `CLK` và `DATA`, cách ly khối thu trong lúc khối phát đang truyền lệnh.
- **Tự động khởi tạo chuột chuẩn IntelliMouse:** tự chờ ổn định nguồn `0,5 s`, phát chuỗi lệnh chuẩn 11 xung (`0xFF` → `0xF3 C8 / 64 / 50` → `0xF2` → `0xF4`) kèm thời gian thiết lập Request-to-Send `5 µs` và lấy mẫu ACK ở cạnh xuống xung thứ 11; tự động nhận diện chuột 3 byte hoặc 4 byte có bánh xe cuộn và tự thử lại khi gặp lỗi hoặc cắm chuột sau khi cấp nguồn.
- **Giải mã chuyển động & điều khiển con trỏ:** tái tạo và bão hòa độ dịch 9 bit có dấu về `-128..+127` (chống đảo chiều khi vẩy chuột nhanh), loại bỏ gói overflow, tự tái đồng bộ sau `4 ms` khi mất byte; cập nhật tọa độ con trỏ `(0..639, 0..479)` và thanh cuộn `(0..520)`.
- **Hiển thị VGA 640×480 @ 60 Hz không dùng BRAM:** dựng hình tổ hợp 4 lớp ở xung điểm ảnh `25 MHz` gồm nền xanh dương, dòng chữ tiếng Việt có dấu `HỌC VIỆN KỸ THUẬT MẬT MÃ` dịch chuyển theo bánh xe cuộn, thanh cuộn bên phải và con trỏ mũi tên `16×16`, đồng bộ hóa toàn bộ tín hiệu ra (`HSYNC`, `VSYNC`, `R`, `G`, `B`) qua tầng thanh ghi chung.
- **4 đèn LED chẩn đoán onboard:** `LD4` (`ready`), `LD5` (`wheel_supported`), `LD6` (`init_error`), `LD7` (`pkt_toggle` nhấp nháy theo mỗi gói chuyển động/cuộn).

## Kiến trúc các module
| Thành phần | Chức năng |
|---|---|
| `ps2_receiver.vhd` | Đồng bộ 2 tầng, lọc glitch `320 ns`, giải mã khung thu PS/2 11 bit (parity lẻ, timeout `200 µs`). |
| `ps2_transmitter.vhd` | Phát lệnh PS/2 11 xung (chờ bus rảnh `50 µs` có timeout `15 ms`, inhibit `140 µs`, RTS `5 µs`, chốt ACK cạnh xuống). |
| `mouse_initializer.vhd` | Máy trạng thái tự động khởi tạo chuột chuẩn IntelliMouse, phát hiện bánh xe cuộn và tự retry khi lỗi. |
| `mouse_decoder.vhd` | Ghép gói 3/4 byte, bão hòa độ dịch 9 bit, lọc overflow và tái đồng bộ gói sau `4 ms`. |
| `cursor_controller.vhd` | Cộng dồn tọa độ con trỏ `(X, Y)` trong biên `640×480` (quy đổi trục Y) và độ lệch cuộn `0..520`. |
| `vga_controller.vhd` | Sinh xung đồng bộ `HSYNC`, `VSYNC`, tọa độ điểm ảnh và vùng hiển thị tích cực `640×480@60 Hz`. |
| `cursor_renderer.vhd` | Dựng hình tổ hợp 4 lớp không dùng BRAM (nền, chữ tiếng Việt có dấu 5×7 phóng 2×2, thanh cuộn, con trỏ 16×16). |
| `mouse_vga_core.vhd` | Module lõi tích hợp toàn bộ nhánh PS/2 – VGA, bus open-drain, thanh ghi đồng bộ VGA và 4 LED chẩn đoán. |
| `design_1.bd` | Block Design kết nối `clk_wiz_0` (`100 MHz → 25 MHz`), `proc_sys_reset_0` (active-low, nối `locked`) và `mouse_vga_core_0`. |
| `pins.xdc` | Ràng buộc chân vật lý cho Pmod VGA (`JB + JC`), PS/2 (`JA1 = G13`, `JA3 = A11`, tắt pull-up nội) và `LD4..LD7`. |

## Những gì đã hoàn thành và kiểm chứng
- **Mô phỏng hành vi (XSim — 3/3 PASS):**
  - `tb_vga_controller.vhd`: kiểm tra trọn khung `800×525` (`420.000` điểm ảnh), quay vòng khung và reset giữa chừng.
  - `tb_ps2_mouse_system.vhd`: kiểm tra khởi tạo 11 xung (đúng 14 byte không echo), di chuyển thường/nhanh bão hòa, dịch âm, wheel, overflow, sai parity và mất byte resync.
  - `tb_mouse_vga_core.vhd`: kiểm tra thoát treo khi bus giữ thấp, lọc gai nhiễu `120 ns`, 4 LED chẩn đoán và tín hiệu VGA đồng thời.
- **Tổng hợp & Thực thi (Vivado 2024.1 trên `XC7A35TICSG324-1L`):**
  - Tài nguyên: `1.046 LUT (5,03%)`, `344 FF (0,83%)`, `0 BRAM`, `1 DSP`, `1 MMCM`, `22 IOB (10,48%)`.
  - Định thời & DRC: `WNS = +13,964 ns`, `WHS = +0,131 ns`, `0 lỗi DRC`.
- **Chạy thực tế trên phần cứng:** triển khai thành công trên kit **Digilent Arty A7-35T** kết nối **Pmod VGA (`JB + JC`)** và chuột PS/2 qua mạch chuyển mức **TXS0108E (`JA`)** — hiển thị VGA sắc nét, điều khiển mượt cả con trỏ chuột và bánh xe cuộn.
  - Video thực nghiệm: [Link video chạy kit](https://drive.google.com/drive/folders/1hapdvutMPeU0TMVPKGb2xul12FRoNSsi)

## Sơ đồ đấu nối phần cứng
- **Pmod VGA:** cắm trực tiếp lên cặp cổng `JB` và `JC` trên Arty A7-35T.
- **Chuột PS/2 ↔ TXS0108E ↔ cổng `JA`:**
  - `JA1 (G13)` ↔ `A1` / `B1` ↔ chân `1` (`Data`) jack PS/2
  - `JA3 (A11)` ↔ `A2` / `B2` ↔ chân `5` (`Clock`) jack PS/2
  - `JA6 (3V3)` ↔ `VA` và `OE` trên TXS0108E
  - `JA5 (GND)` ↔ `GND` chung giữa Arty A7, TXS0108E, chân `3` (`GND`) jack PS/2 và nguồn `5 V`
  - Nguồn `+5 V` (`5V0`) ↔ `VB` trên TXS0108E và chân `4` (`+5V`) jack PS/2
