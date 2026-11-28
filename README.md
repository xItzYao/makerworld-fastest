# makerworld-fastest

讓 **makerworld.com.cn** 不再卡住轉圈圈的小工具（Windows）。

## 為什麼會很慢

makerworld.com.cn 的伺服器在中國大陸，DNS 每次會隨機給你其中一台。有些節點從台灣（或其他地區）時常連不上或很慢，剛好分到那台，網頁就會一直轉，直到瀏覽器放棄重試。

這個工具會把所有節點測一遍，把**最快、而且沒有連線失敗**的那台寫進 `hosts`，之後瀏覽器就只會連到那台。

它處理三個網域：

| 網域 | 用途 |
|---|---|
| `makerworld.com.cn` | 網頁本身 |
| `public-cdn.bblmw.cn` | 模型圖片 |
| `makerworld.bblmw.cn` | 其他靜態資源 |

## 使用方式

1. 下載：點右上角綠色 **Code → Download ZIP**，解壓縮到任意資料夾。
2. 想上 MakerWorld 時，雙擊 **`開啟MakerWorld.cmd`**。
3. 出現 UAC 視窗按「是」（修改 hosts 需要管理員權限）。
4. 等約 10～20 秒測速，完成後會自動打開 makerworld.com.cn。視窗會列出每台伺服器的速度，按 Enter 關閉。

不會常駐、不會排程，只有你執行時才會動。節點的狀況會隨時間變化，覺得又變慢時再執行一次即可。

> 若 Chrome 剛剛才開過這個網站，可能會沿用舊的伺服器約 1 分鐘，重新整理一次就好。

## 還原

雙擊 **`還原hosts.cmd`**，會移除本工具寫入的設定，恢復成一般 DNS。

第一次執行時，原本的 hosts 會備份成 `C:\Windows\System32\drivers\etc\hosts.bak-makerworld-script`。

## 它會改什麼

- 只修改 `C:\Windows\System32\drivers\etc\hosts`，寫入一個以 `# --- MakerWorld FASTEST START ---` 開頭的區塊。
- hosts 裡其他指定上面三個網域的行會被移除（避免同一個網域有兩個 IP 互相衝突），其他內容不動。
- 會清除 Windows DNS 快取（`ipconfig /flushdns`）。
- 測速只是對每個節點的 443 埠建立 TCP 連線，不會傳送任何資料，也不會連到 MakerWorld 以外的地方（DNS 查詢除外）。

## 指令列參數

```powershell
.\makerworld-fastest.ps1            # 測速、寫入 hosts、打開網站
.\makerworld-fastest.ps1 -NoOpen    # 測速、寫入 hosts，不開網站
.\makerworld-fastest.ps1 -DryRun    # 只測速，不改 hosts（不需要管理員權限）
.\makerworld-fastest.ps1 -Restore   # 移除設定
```

## 注意

- 僅支援 Windows（Windows 10 / 11 內建的 PowerShell 5.1 即可）。
- 腳本內建的節點清單是 2026 年 11 月從台灣測得的；每次執行都會重新向多個 DNS 查詢並實際測速，所以在其他地區也會選出當下最快的節點。
- 本工具與 Bambu Lab / MakerWorld 無關，非官方。

## License

MIT
