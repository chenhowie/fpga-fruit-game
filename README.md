# FPGA 體感切水果：紅色手套追蹤

## VGA 遊戲與上板測試

下載 `main` 的完整專案，用 `hardware/ov7670-nexys-a7/build.tcl` 重新建置並燒錄。接上 VGA 螢幕，攝影機會以全螢幕鏡像顯示。用紅手套把發光圓點移到 Classic、Arcade 或 Zen 上，停滿兩秒，外框順時針填滿後進入 3、2、1 倒數。手套離開畫面時會暫停，回到畫面後自動繼續。步驟、接線與延遲驗收都在[上板教學](hardware/ov7670-nexys-a7/README.md)。

## Windows 快速開始：用 USB 看攝影機截圖

1. 在 GitHub 點 **Code → Download ZIP**，把整份專案解壓縮到 `C:\fpga`。GitHub ZIP 預設解出 `fpga-fruit-game-main` 資料夾。如果你的資料夾名稱或位置不同，改下面兩處路徑。
2. 在 **Vivado 下方的 Tcl Console** 貼上：

   ```tcl
   source {C:/fpga/fpga-fruit-game-main/hardware/ov7670-nexys-a7/build.tcl}
   ```

3. 建置完成後，把 USB 線接到板子的 **USB PROG**，在 **Hardware Manager → Open Target → Auto Connect → Program Device** 選 Tcl Console 印出的 `camera_tracker_top.bit` 並燒錄。等板上 **LD1** 亮。
4. 在 Windows **裝置管理員 → 連接埠（COM 和 LPT）**查板子的 COM 編號。開啟 **PowerShell**，貼上下列兩行，把 `COM5` 換成你的編號：

   ```powershell
   cd C:\fpga\fpga-fruit-game-main\hardware\ov7670-nexys-a7
   powershell -NoProfile -ExecutionPolicy RemoteSigned -File .\take_snapshot.ps1 -Port COM5
   ```

PowerShell 會儲存並開啟 `ov7670-snapshot.bmp`，每執行一次會抓一張 160×120 彩色截圖。這個流程只需要攝影機和 USB PROG 線。接線、排查和 VGA 遊戲操作見[完整上板教學](hardware/ov7670-nexys-a7/README.md)。

這一版可以用 testbench 餵 RGB444 像素，驗證紅色遮罩和手套座標。板上整合時，把攝影機解碼後的像素接到追蹤器，再把座標送給 VGA 游標及遊戲邏輯。

```text
RGB444 + 像素座標 → 紅色遮罩 → 累加 x、y 和命中數 → 每幀計算重心
                         │                           │
                         └─ 像素遮罩（除錯）          └─ 手套座標（游標）
```

- `rtl/glove_tracker.sv` 每個有效像素判斷一次顏色，逐幀累計符合條件的像素。符合的像素夠多時，輸出 `sum_x/count`、`sum_y/count` 取整數的結果。
- `rtl/unsigned_divider.sv` 無號整數除法。X 和 Y 各用一個多週期除法器，在幀結束後並行計算。
- `sim/tb_glove_tracker.sv` 自動檢查遮罩與座標，測錯會顯示預期值和實際值。

## 在 Vivado 模擬

1. 建一個 RTL Project。在 **Design Sources** 加入兩個 `rtl/*.sv` 檔，在 **Simulation Sources** 加入 `sim/tb_glove_tracker.sv`。三個檔案都設成 SystemVerilog。
2. 在 **Simulation Sources** 對 `tb_glove_tracker` 按右鍵，選 **Set as Top**。
3. 選 **Run Simulation → Run Behavioral Simulation**，再按 **Run All**。Tcl Console 顯示 `PASS all glove_tracker tests` 即為通過。這一步無須接板或設定腳位。

如果有 Icarus Verilog，在這份 README 所在的資料夾執行：

```text
iverilog -g2012 -Wall -s tb_glove_tracker -o glove_tracker.vvp rtl/unsigned_divider.sv rtl/glove_tracker.sv sim/tb_glove_tracker.sv
vvp glove_tracker.vvp
```

需要看波形時，可用 `vvp glove_tracker.vvp +vcd` 產生 `glove_tracker.vcd`。在 Vivado 可直接把 `pixel_match`、`frame_end`、`frame_ready`、`result_valid`、`hand_present`、`hand_x`、`hand_y` 加到波形。

| 測試 | 預期 |
| --- | --- |
| X 10–13、Y 20–23 的 4×4 紅色矩形，最後一個像素和 `frame_end` 同拍 | `hand_present=1`，座標 (11, 21) |
| 上一幀在除法時先收下一幀的第一個像素 | 下一幀的座標為 (107, 80)，累加包含第一個像素 |
| 只有 15 個符合的像素，另外插入幾個不符合門檻的像素 | `hand_present=0`，低於預設的 16 個 |
| 只有灰色 | `hand_present=0`，座標清為 (0, 0) |
| 320×240 整幀都是紅色 | 座標 (159, 119)，檢查滿幀位寬 |
| 滿幀紅色後只有右下角一排紅色 | 座標 (311, 239)，檢查上一幀的累加已清空 |

## 接到板子上

要上板玩單人版本，從 [Nexys A7 遊戲操作教學](hardware/ov7670-nexys-a7/README.md) 開始，內含接線表、Vivado 建置腳本、VGA 預覽及遊戲驗收步驟。以下是將追蹤器整合到其他攝影機專案時的介面說明。

1. **先確認攝影機畫面。** 用組裡的攝影機模組把畫面顯示在 VGA。將解碼後、寬高正確的像素接進追蹤器。預設是 320×240、`pixel_rgb={R[3:0], G[3:0], B[3:0]}`。若原本輸出 RGB565，分別取 R、G、B 各通道的高四位。若用其他解析度，調整 `FRAME_WIDTH` 和 `FRAME_HEIGHT`。
2. **先看遮罩，再看座標。** 每個像素完整組好時送一次 `pixel_valid`，同步提供從零開始的 `pixel_x/y`。RGB444 可從 `red_min=8`、`red_delta=3` 開始。把手套放在左、中、右測試，並移開手套確認 `hand_present` 清除。背景若出現大片白色遮罩，先檢查 byte/channel 順序，再調門檻。
3. **用 ILA 核對每幀結果。** 在像素時脈域抓 `frame_end`、`frame_ready`、`result_valid`、`hand_present` 和座標。每幀送一次 `frame_end`，可和最後一個像素同拍，或在最後一個像素之後且下一幀第一個像素之前送出。若 `frame_ready` 為低時送了 `frame_end`，該幀會清除累加且不產生結果。以 320×240 的預設設定，有手套時的 `result_valid` 會在幀結束後第 27 個時脈拉高一拍，像素太少時則在接受 `frame_end` 的同一個上升緣更新結果。
4. **把游標接到 VGA。** `result_valid` 有效時讀取 `{hand_present, hand_x, hand_y}`，這三個輸出會保留到下一筆結果。若 VGA 使用獨立時脈，用交握或非同步 FIFO 一起傳送這組資料，並在 VGA 幀邊界更新顯示座標。320×240 到 640×480 時，X、Y 各乘 2。先確認十字游標會跟手移動，再接碰撞判斷。

板上時序、擷取格式及光線下的實際門檻需用你們的板子測。
