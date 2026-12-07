# OV7670 與 Nexys A7-100T 上板測試

這份專案使用攝影機的即時像素驗證紅色物體追蹤，結果顯示在板上的 LED。
適用對外提供 D0–D7、PCLK、VSYNC、HREF、XCLK、SIOC、SIOD 的平行 DVP 模組。
若模組上有 FIFO 且排針是 RCLK、WEN、RRST 等 FIFO 介面，需使用不同的接收程式。

## 接線

先斷電。此 XDC 使用 3.3 V LVCMOS。以下直接接線適用訊號可與 3.3 V FPGA 介面相容的模組。
VCC 按模組板標示供電，只有標明可用 3.3 V 的模組才接 Pmod 的 3.3 V。
若模組訊號電壓不同，請使用對應電平轉換。SIOC／SIOD 需開漏上拉。
如果模組已有上拉，沿用模組的上拉。若沒有，且模組支援 3.3 V I/O，
在 SIOC 和 SIOD 各接一顆約 4.7 kΩ 電阻到 3.3 V。

| OV7670 排針 | Nexys A7 Pmod 腳位 |
|---|---|
| D0、D1、D2、D3 | JA1、JA2、JA3、JA4，依序 |
| D4、D5、D6、D7 | JA7、JA8、JA9、JA10，依序 |
| VSYNC | JB1 |
| HREF | JB2 |
| XCLK 或 MCLK | JB3 |
| SIOC 或 SCL | JB4 |
| SIOD 或 SDA | JB7 |
| RESET（低電位有效） | JB8，若模組引出此腳 |
| PWDN | JB9，若模組引出此腳 |
| PCLK | JB10 |
| GND | JB5 或 JB11 |
| VCC | 依模組供電規格，3.3 V Pmod 電源為 JB6 或 JB12 |

## 在 Vivado 建置與燒錄

1. Clone 整份 GitHub repo 或下載整份 repo 的 ZIP 並解壓縮，例如 C:/fpga/fpga-fruit-game。
   保留 repo 的資料夾結構，建置腳本會使用 repo 內 rtl/ 的手套追蹤核心。
2. 開啟 Vivado，在下方 Tcl Console 輸入下列命令，路徑換成自己的解壓位置。

   ```tcl
   source {C:/fpga/fpga-fruit-game/hardware/ov7670-nexys-a7/build.tcl}
   ```

   腳本建立 Nexys A7-100T 的 Vivado 專案、加入來源和 XDC、設定 top、跑綜合與實作。
   如果要用 GUI 手動加檔，把本目錄的三個 .sv 和 repo 的 rtl/ 內兩個 .sv 加入 Design Sources，
   再把本目錄的 .xdc 加入 Constraints，
   將 camera_tracker_top 設成 Design Top，Part 選 xc7a100tcsg324-1，再按 Generate Bitstream。
3. 確認建置完成且 build/timing_summary.txt 內時序通過。
   .bit 位於 build/ov7670_tracker.runs/impl_1/camera_tracker_top.bit。
4. 接板子的 USB JTAG 並上電。在 Vivado 點 Open Hardware Manager → Open Target →
   Auto Connect → Program Device，選剛產生的 .bit。

## 實測

| LED | 意義 |
|---|---|
| LD0 | SCCB 初始化指令已送完 |
| LD1 | 最近一秒內收到完整的 640×480 畫面 |
| LD2 | 偵測到紅色物體 |
| LD3／LD4／LD5 | 紅色重心位於攝影機座標的左／中／右三分之一 |
| LD6 | 初始化時沒有觀察到 SCCB 位址 ACK。以 LD1 判斷是否已收到有效尺寸的影像 |

先等 LD0 和 LD1 亮。用明亮、均勻的光照，把一塊鮮紅物體放在畫面中間，
應看到 LD2 和 LD4 亮。往兩側移動時 LD3 或 LD5 會亮，實際左右取決於鏡頭方向。
把紅色物體移開，LD2 到 LD5 應熄滅，LD1 仍亮。

LD0 亮但 LD1 不亮時，先依接線表核對 GND、XCLK、PCLK、VSYNC、HREF，
並檢查 LD6 與 SCCB 上拉。LD1 亮但紅色亮燈不符時，核對 D0–D7 順序，
以及攝影機的 RGB565 高位元組是否先出。預設門檻在 camera_tracker_top.sv，
red_min 為 8，red_delta 為 3。

本測試的畫面由 OV7670 輸入，觀測介面是 LED。VGA 畫面與切水果計分屬於後續整合。
腳位依 Digilent Nexys-A7-100T-Master.xdc，初始化的 VGA/RGB565 設定參考 Linux OV7670 驅動。
