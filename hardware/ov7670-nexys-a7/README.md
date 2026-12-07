# FPGA 體感切水果｜Nexys A7-100T

用 OV7670 拍攝紅色手套，揮手操控 VGA 上的黃色十字切水果。即時攝影機畫面會左右鏡像並鋪滿螢幕，水果、炸彈、分數和十字游標疊在影像上。板上 LED 可用來檢查收圖和追蹤。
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

1. Clone 整份 GitHub repo，或下載整份 repo 的 ZIP 並解壓縮到本機，例如 C:/fpga/fpga-fruit-game。
   保留 repo 的資料夾結構，建置腳本會使用 repo 內 rtl/ 的手套追蹤核心。
2. 開啟 Vivado，在下方 Tcl Console 輸入下列命令，路徑換成自己的解壓位置。

   ```tcl
   source {C:/fpga/fpga-fruit-game/hardware/ov7670-nexys-a7/build.tcl}
   ```

   腳本建立 Nexys A7-100T 的 Vivado 專案、加入來源和 XDC、設定 top、跑綜合與實作。
   如果要用 GUI 手動加檔，把本目錄的所有 .sv 和 repo 的 rtl/ 內兩個 .sv 加入 Design Sources，
   再把本目錄的 .xdc 加入 Constraints，
   將 camera_tracker_top 設成 Design Top，Part 選 xc7a100tcsg324-1，再按 Generate Bitstream。
3. 確認建置完成且 build/timing_summary.txt 內時序通過。
   .bit 位於 build/ov7670_tracker.runs/impl_1/camera_tracker_top.bit。
4. 接板子的 USB JTAG 並上電。在 Vivado 點 Open Hardware Manager → Open Target →
   Auto Connect → Program Device，選剛產生的 .bit。

## 用 USB 看攝影機截圖

這個功能使用板上 **USB PROG** 接孔的 UART。燒錄本版 bitstream 後，保留同一條 USB 線，
確認 LD1 亮。每次執行指令，會取得一張 160×120 的彩色截圖，約兩秒傳完。

1. 在 Windows **裝置管理員 → 連接埠（COM 和 LPT）** 查看板子的 COM 編號。
   也可以在 PowerShell 執行 `[System.IO.Ports.SerialPort]::GetPortNames()`。
2. 在 Windows 開啟 PowerShell，進到本 README 所在資料夾。以下以 COM5 為例，換成你的編號。

   ```powershell
   powershell -NoProfile -ExecutionPolicy RemoteSigned -File .\take_snapshot.ps1 -Port COM5
   ```

3. 指令會存下並開啟 `ov7670-snapshot.bmp`。移動手套後可以再執行一次。
   如果下載的腳本被 Windows 封鎖，可在 `take_snapshot.ps1` 的檔案內容中解除封鎖後再執行。
   若顯示 COM 埠已在使用，關閉正在讀取同一 COM 埠的序列終端機。

## 接螢幕、開始遊戲

1. 把 VGA 線接到板上 VGA 接頭，螢幕輸入選 VGA／PC。HDMI 螢幕需要 VGA 輸入、HDMI 輸出的主動轉換器。VGA 輸出是 640×480、約 60 Hz。
2. 燒錄後，先把 **SW2 撥到 ON**，應看到全螢幕鏡像攝影機預覽。沒有完整影像時會顯示四色直條。確認 LD1 亮，拿紅手套在鏡頭前測 LD2。確認完成後把 **SW2 撥回 OFF**，在同一張全螢幕影像上顯示遊戲。
3. 用 **SW1、SW0** 設定難度，然後按住板子中間 **BTNC** 約半秒並放開。難度會在每局開始時讀取，對照下方 LEVEL 表格。
4. 場上最多同時有三個目標。水果和炸彈會從畫面左右兩側拋出。用黃色十字劃過水果即可得分、加時間，碰到黑色紅框炸彈會扣時間。
5. 畫面上方顯示 SCORE（分數）、BEST（最高分）、TIME（剩餘秒數）、COMBO（連擊）和 LEVEL（難度）。GAME OVER 後再按 BTNC 開新一局。最高分跨局保留，斷電或重新燒錄後歸零。
6. 要聽音效，將耳機或主動式喇叭接到板上的 3.5 mm 音訊輸出。切中、炸彈與遊戲結束使用不同音高。

### LEVEL 與 COMBO 規則

LEVEL 由開局時的 SW1、SW0 決定，整局固定。場上有空位時依下表發射，較高難度的目標也會飛得更快。

| SW1、SW0 | LEVEL | 起始時間 | 切中水果 | 切中炸彈 | 發射間隔 | 炸彈頻率 |
|---|---|---|---|---|---|---|
| 00 | 1 簡單 | 30 秒 | +2 秒 | −5 秒 | 約 0.53 秒 | 每 5 個目標 1 顆 |
| 01 | 2 普通 | 25 秒 | +2 秒 | −5 秒 | 約 0.37 秒 | 每 4 個目標 1 顆 |
| 10 或 11 | 3 困難 | 20 秒 | +1 秒 | −10 秒 | 約 0.23 秒 | 每 3 個目標 1 顆 |

TIME 每秒倒數，最多存到 60 秒，歸零時遊戲結束。若同一幀切到水果與炸彈，先合計加減時間，
再把結果限制在 0 到 60 秒之間。同一幀切到多顆炸彈時，逐顆計算扣時。
水果切中會分成兩半並顯示分數，成功加時會亮起 TIME 和加時數字，切到炸彈會閃紅框。

連切水果依序每顆加 1、2、3 分，之後每顆最多加 3 分。一刀切到多顆會累計得分。
漏接水果時只重置 COMBO，時間照常倒數且保持安靜。炸彈也會重置 COMBO。
若重置和水果命中發生在同一幀，該幀命中的水果各加 1 分，下一顆從 1 分重新起算。

## 確認新版 VGA 延遲

OV7670 在 640×480 VGA 模式的額定上限為 30 fps。用 24 MHz XCLK，將 CLKRC 設成直通，
停用夜間模式的延長幀週期，並在 RGB565 初始化最後重寫 CLKRC。自動曝光仍開啟。
燒錄後觀察 **LD7**，持續亮表示 FPGA 收到完整畫面的速度約為 **29–31 fps**。
光線太暗時，影像可能較暗，搭配均勻光源測試。 [OV7670 模組規格](https://github.com/microrobotics/OV7670-V2/blob/main/00_OV7670-V2_cmos_camera_Datasheet.pdf)

VGA 在垂直空白期間釋放舊緩衝區。
只要緩衝區在下一幀第一個像素到達前已釋放，FPGA 就會收下整幀。
手套重心則仍在每張完整攝影機畫面結束後更新。

燒錄後先開啟 **SW2**，在鏡頭前快速揮動紅手套，確認全螢幕影像跟得上，並觀察 **LD1** 是否穩定亮。
再關閉 **SW2**，確認黃色十字對準全螢幕影像中的手套。
要量實際延遲，可以用手機慢動作同時拍到真實手套和 VGA 螢幕，計算動作到畫面出現相同動作相隔幾幀。

## 第一次上板的驗收

| 操作 | 預期結果 |
|---|---|
| SW2 開啟查看預覽 | 手移動時攝影機畫面跟著更新，LD1 亮 |
| SW2 關閉，紅手套從左移到右 | 全螢幕影像與黃色十字一起移動，水果與分數疊在影像上 |
| 按 BTNC，揮手劃過兩顆水果 | 分數先加 1 再加 2，COMBO 顯示 2 |
| 移開紅手套再放回 | 黃色十字先消失，重新出現時從新座標開始 |
| 切到水果 | 水果分開、有分數提示，加時時 TIME 亮起 |
| 切到炸彈 | 螢幕邊框短暫閃紅並扣時 |
| 讓水果掉落 | COMBO 歸零，TIME 照常倒數 |
| TIME 歸零後按 BTNC | 依選定難度顯示新一局的起始時間，BEST 保留 |

## 檢查攝影機色偏

燒錄後把 SW2 撥到 ON，讓鏡頭在平常遊戲的光線下對著白紙幾秒，等自動白平衡穩定。
初始化會設定 OV7670 的 RGB 增益並啟用自動白平衡。
如果白紙仍明顯偏綠，可以在斷電後暫時拔掉攝影機，重新上電並經 USB PROG 燒錄，
再看純預覽的測試色條。從左到右應是紅、綠、藍、白。色條也不正確時，先檢查 VGA 線和螢幕；
色條正常時，再檢查攝影機畫面、接線和光源。 [白平衡設定參考](https://github.com/torvalds/linux/blob/master/drivers/media/i2c/ov7670.c)

## 用 LED 驗證追蹤

| LED | 意義 |
|---|---|
| LD0 | SCCB 初始化指令已送完 |
| LD1 | 最近一秒內收到完整的 640×480 畫面 |
| LD2 | 偵測到紅色物體 |
| LD3／LD4／LD5 | 紅色重心位於 VGA 鏡像畫面的左／中／右三分之一 |
| LD6 | 初始化時沒有觀察到 SCCB 位址 ACK。以 LD1 判斷是否已收到有效尺寸的影像 |
| LD7 | 最近的有效攝影機幀間隔換算約為 29–31 fps |

先等 LD0 和 LD1 亮。用明亮、均勻的光照，把一塊鮮紅物體放在畫面中間，
應看到 LD2 和 LD4 亮。往畫面左／右側移動時 LD3／LD5 分別點亮。
把紅色物體移開，LD2 到 LD5 應熄滅，LD1 仍亮。

LD0 亮但 LD1 不亮時，先依接線表核對 GND、XCLK、PCLK、VSYNC、HREF，
並檢查 LD6 與 SCCB 上拉。LD1 亮但紅色亮燈不符時，核對 D0–D7 順序，
以及攝影機的 RGB565 高位元組是否先出。預設門檻在 camera_tracker_top.sv，
red_min 為 8，red_delta 為 3。遊戲版另外啟用高飽和紅色篩選，
紅色通道必須至少是綠色、藍色各自的兩倍，減少偏橘、偏粉的膚色拉偏手套重心。
燒錄後先讓裸手單獨進入畫面，預期 LD2 保持熄滅，再戴手套確認黃色十字對準手套。

## RTL 模擬

在整份專案根目錄，用 Bash 和 Icarus Verilog 執行：

```bash
iverilog -g2012 -Wall -s tb_fruit_game -o /tmp/fruit_game.vvp \
  hardware/ov7670-nexys-a7/fruit_game.sv sim/tb_fruit_game.sv
vvp /tmp/fruit_game.vvp
```

這組測試涵蓋左右拋射、揮手線段、追蹤中斷、倒數與加時、炸彈、漏接、切中效果、遊戲結束與重新開始。
硬體建置和時序以 Vivado 的報告為準。

腳位依 Digilent Nexys-A7-100T-Master.xdc，初始化的 VGA/RGB565 設定參考 Linux OV7670 驅動。
