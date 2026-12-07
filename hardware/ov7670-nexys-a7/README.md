# FPGA 體感切水果｜Nexys A7-100T

用 OV7670 拍攝紅色手套，揮手操控 VGA 上的發光圓點切水果。即時攝影機畫面會左右鏡像並鋪滿螢幕，水果、炸彈、分數和游標疊在影像上。板上 LED 可用來檢查收圖和追蹤。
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
   把本目錄的兩個 .mem 加入 Design Sources 的 Memory Initialization Files，再把 .xdc 加入 Constraints，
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
2. 燒錄後會顯示全螢幕鏡像的即時影像。沒有完整影像時，背景是四色直條。確認 LD1 亮，拿紅手套在鏡頭前測 LD2 和發光圓點。
3. 用紅手套把發光圓點移到畫面中央的 **Classic、Arcade 或 Zen** 卡片上，瞄上去時卡片會放大，外框從上方中央順時針填滿。停滿兩秒後進入 **3、2、1** 倒數。移出卡片或換到另一張卡片會重算停留時間。
4. 用發光圓點劃過水果。切口和短暫刀光會跟著揮手的斜度，兩半果肉向切口兩側飛開，帶果汁和分數浮標。切到炸彈會閃紅框。要聽音效，將耳機或主動式喇叭接到板上的 3.5 mm 音訊輸出。
5. 倒數或遊戲中把手套移出鏡頭，畫面顯示 **PAUSED / SHOW HAND**，倒數、回合時間和水果動作會暫停。手套回到畫面並持續被追蹤約 0.2 秒後會自動繼續。結算會顯示切中、漏接、碰到炸彈和最大 Combo。停在 **REPLAY** 兩秒重玩同模式，或停在 **MENU** 兩秒回選單。

| 選單位置 | 玩法 | 回合與出果規則 |
|---|---|---|
| 左 | Classic | 漏接三顆或切到炸彈就結束。每次隨機以 4–6 顆為門檻，達到後下一組安排炸彈。切中青色護盾水果可抵銷一次漏接或一次炸彈。心形顯示剩餘漏接機會。 |
| 中 | Arcade | 60 秒，漏接無罰，連切與散拋較常出現。每第三組包含一顆炸彈，切到炸彈每顆扣 8 分。特殊水果和最後十秒衝刺在 Arcade 出現。 |
| 右 | Zen | 90 秒，漏接無罰。單顆和接力雙顆較常出現，只有水果。 |

### 出果與刀光

一般組合會抽單顆、接力雙顆、橫向或斜向三連切，或四顆散拋。每顆有自己的起點和速度，
空中最多四個目標。上一組仍有水果時，只要下一組放得下就會接著發射。炸彈組等畫面清空再出，
水果和炸彈走左右分離的路線。

水果起飛速度倍率為 0.7，頂點附近降到 0.4，再逐步加速落下。各顆約 0.70–0.89 秒到頂，
最高的水果中心到 y=96，等於從畫面底部往上 80%。果身完全掉出下緣時才算漏接。

紅色櫻桃的果身約 44 像素寬，切擊半寬為 26 像素。柳橙和西瓜的半寬分別是 22、30 像素。
切擊沿相鄰兩筆有效手套座標之間的線段判定。

發光圓點直接跟隨攝影機追蹤到的手套座標，刀光和切擊也沿同一條路徑。手套離開畫面時會清除游標和刀光。

### 特殊水果及最後衝刺

| 特殊水果 | 效果 |
|---|---|
| 冰藍色 | 凍結水果、出果和回合倒數約 2 秒，期間仍可切水果 |
| 紫色 | 後續約 5 秒內，水果基本分加倍 |
| 亮綠色 | 從左右交替拋出 10 顆獎勵水果，空中最多四個目標 |
| 青色 | Classic 給一層護盾，抵銷下一次漏接或炸彈 |
| 金色 | 切中加 10 分，雙倍期間為 20 分 |

雙顆接力有機會換成左右交叉拋，兩顆會接近畫面中央。Arcade 最後 10 秒加快補果並有倒數提示音，最後約 4 秒安排固定三連切。最後一組開始後停止補果。

### VGA 特效

櫻桃、柳橙和西瓜各有八張 Blender 預渲染的旋轉影格。切開的果肉會翻轉，露出果皮和不同的切面紋理。
快揮的殘影更長，結算 Combo 時會沿該刀方向亮一下。切中水果會彈出大字分數和果汁飛濺。連切成功時，螢幕上方顯示命中顆數和額外分數，
背景會亮起一圈半透明衝擊波；炸彈命中會短暫染紅攝影機畫面，Arcade 結算時顯示扣分。
開局有模式大標與掃光，結算會放大本局分數和 BEST，刷新紀錄會顯示 NEW BEST。
Classic 的 LEFT 用心形表示剩餘機會；限時模式在最後十秒將倒數轉為琥珀色，
最後三秒會加紅色邊框。

### 計分與 Combo

- 櫻桃 3 分，柳橙和西瓜各 1 分，在一刀結束時結算。一次揮手切到三顆額外加 2 分，切到四顆以上額外加 4 分。分開揮手會各自結算。
- Arcade 同一刀切到炸彈時，保留基本水果分、取消該刀 Combo，再扣炸彈分數。分數最低為 0。倒數歸零或 Classic 結束時，包含該幀已命中的水果一起結算。
- 使用新攝影機座標，兩點位移的水平與垂直絕對值合計至少 8 像素才算揮動。反向、手套消失、200 ms 沒有符合門檻的移動，或單刀滿 300 ms 時結算。手套重新出現時會先建立新座標。
- 各玩法分別保留 BEST，結算時只寫入提高的紀錄。下次開機載入遊戲後會從板上 Flash 讀回。

### BEST 與配置 Flash

遊戲在支援的 Nexys A7-100T 16 MiB 配置 Flash 上，以 8-byte 紀錄追加寫入 `0xFF0000–0xFFFFFF`。此範圍保留給本專案的 BEST。程式會辨認晶片、驗證空白紀錄與寫後讀回，且只追加到空白位址。寫入中斷留下的壞紀錄會在下次開機時跳過。若用 Vivado 重刷 Flash，整顆晶片擦除也會清除 BEST。用 USB JTAG 燒錄新的 `.bit` 後可直接讀回已保存的紀錄。

## 確認新版 VGA 延遲

OV7670 在 640×480 VGA 模式的額定上限為 30 fps。用 24 MHz XCLK，將 CLKRC 設成直通，
停用夜間模式的延長幀週期，並在 RGB565 初始化最後重寫 CLKRC。自動曝光仍開啟。
燒錄後觀察 **LD7**，持續亮表示 FPGA 收到完整畫面的速度約為 **29–31 fps**。
光線太暗時，影像可能較暗，搭配均勻光源測試。 [OV7670 模組規格](https://github.com/microrobotics/OV7670-V2/blob/main/00_OV7670-V2_cmos_camera_Datasheet.pdf)

VGA 在垂直空白期間釋放舊緩衝區。
只要緩衝區在下一幀第一個像素到達前已釋放，FPGA 就會收下整幀。
手套重心則仍在每張完整攝影機畫面結束後更新。

燒錄後，在鏡頭前快速揮動紅手套，確認全螢幕影像和發光圓點都跟得上，並觀察 **LD1** 是否穩定亮。
要量實際延遲，可以用手機慢動作同時拍到真實手套和 VGA 螢幕，計算動作到畫面出現相同動作相隔幾幀。

## 第一次上板的驗收

| 操作 | 預期結果 |
|---|---|
| 紅手套從左移到右 | 鏡像中的手套與發光圓點一起移動，LD1 亮 |
| 把紅手套的發光圓點停在任一玩法卡片 | 卡片放大，邊框順時針走完一圈。停滿兩秒顯示 3、2、1 |
| 在開局倒數或遊戲中移開紅手套，再移回 | 顯示 PAUSED，倒數、回合時間和水果動作停住，手套回來後從原處繼續 |
| 觀察 Arcade 連續出果 | 單顆、接力、三連切和散拋交替出現，最高的水果飛到離上緣約 96 像素 |
| 用刀光掃過櫻桃邊緣 | 可見果身寬約 44 像素，有少量擦邊容錯 |
| Arcade 用一刀與三刀各切三顆同類水果 | 一刀三顆比三刀多得 2 分，一刀四顆有 4 分獎勵 |
| Classic 漏接三顆或切到炸彈 | 回合結束並更新 Classic 的 BEST |
| Arcade 60 秒及 Zen 90 秒 | 倒數後結算，兩個模式的 BEST 分開保存 |

## 檢查攝影機色偏

燒錄後在待機畫面，讓鏡頭在平常遊戲的光線下對著白紙幾秒，等自動白平衡穩定。
初始化會設定 OV7670 的 RGB 增益並啟用自動白平衡。
如果白紙仍明顯偏綠，可以在斷電後暫時拔掉攝影機，重新上電並經 USB PROG 燒錄，
再看待機畫面的背景測試色條。從左到右應是紅、綠、藍、白。色條也不正確時，先檢查 VGA 線和螢幕；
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
燒錄後先讓裸手單獨進入畫面，預期 LD2 保持熄滅，再戴手套確認發光圓點對準手套。

## RTL 模擬

在整份專案根目錄，用 Bash 和 Icarus Verilog 執行下列指令。

```bash
fpga=hardware/ov7670-nexys-a7
game_sources=("$fpga"/{fruit_rules,fruit_arc,fruit_spawner,fruit_game}.sv)
for suite in tb_fruit_game tb_fruit_system tb_fruit_features tb_hand_menu; do
  iverilog -g2012 -Wall -s "$suite" -o "/tmp/$suite.vvp" \
    "${game_sources[@]}" "$fpga/hand_menu.sv" "sim/$suite.sv" &&
  vvp "/tmp/$suite.vvp" || break
done
iverilog -g2012 -Wall -s tb_fruit_best_flash -o /tmp/fruit-best.vvp \
  "$fpga/fruit_best_flash.sv" sim/tb_fruit_best_flash.sv && vvp /tmp/fruit-best.vvp
iverilog -g2012 -Wall -s tb_fruit_textures -o /tmp/fruit-art.vvp \
  "$fpga"/{fruit_rules,game_display}.sv sim/tb_fruit_textures.sv && vvp /tmp/fruit-art.vvp
```

測試涵蓋六條軌跡、各模式 150 組排程、櫻桃切擊邊緣、30 fps 橫向與斜向三連切、炸彈、漏接和手套暫停。
若要重算軌跡表，可執行 `python "$fpga/generate_fruit_arc.py" > "$fpga/fruit_arc.sv"`。
另有特殊水果、衝刺、重玩、Flash 模型和旋轉影格的檢查。兩個 .mem 已隨專案提供，上板建置會直接載入。
如果要重做 3D 圖案，可在本目錄執行 `blender -b --factory-startup -t 4 -P generate_fruit_sprites.py -- fruit_sprites.mem`。
硬體建置和時序以 Vivado 的報告為準。

腳位依 Digilent Nexys-A7-100T-Master.xdc，初始化的 VGA/RGB565 設定參考 Linux OV7670 驅動。
