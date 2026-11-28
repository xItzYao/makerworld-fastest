# MakerWorld CN 最快伺服器選擇器  https://github.com/xItzYao/makerworld-fastest
# 測試 makerworld.com.cn 及其圖片伺服器的所有節點，把最快的寫進 hosts，然後打開網站。
# 需要管理員權限（修改 C:\Windows\System32\drivers\etc\hosts），第一次執行會先備份 hosts。
#   makerworld-fastest.ps1            測速、寫入 hosts、打開網站
#   makerworld-fastest.ps1 -Restore   移除本腳本寫入的 hosts 設定（恢復成一般 DNS）
#   makerworld-fastest.ps1 -DryRun    只測速，不改 hosts、不開網站
param([switch]$Restore, [switch]$DryRun, [switch]$NoOpen)

$Names      = @('makerworld.com.cn', 'public-cdn.bblmw.cn', 'makerworld.bblmw.cn')
# 這台電腦自己設定的 DNS ＋ 幾個公開 DNS（不同 DNS 會回傳不同節點，問越多候選越多）
$PublicDns  = @('168.95.1.1', '8.8.8.8', '1.1.1.1', '223.5.5.5', '119.29.29.29')
$SystemDns  = @(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
                ForEach-Object { $_.ServerAddresses } | Where-Object { $_ -and $_ -notlike '127.*' })
$DnsServers = @($SystemDns + $PublicDns | Select-Object -Unique)
$Rounds     = 4
$TimeoutMs  = 3000
$HostsPath  = "$env:SystemRoot\System32\drivers\etc\hosts"
$Backup     = "$HostsPath.bak-makerworld-script"
$Start      = '# --- MakerWorld FASTEST START ---'
$End        = '# --- MakerWorld FASTEST END ---'

# 需要管理員權限才能改 hosts：不是管理員就自動以管理員重新開啟
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $DryRun -and -not $isAdmin) {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($Restore) { $a += '-Restore' }
    if ($NoOpen)  { $a += '-NoOpen' }
    Start-Process powershell -Verb RunAs -ArgumentList $a
    exit
}

function Remove-OurEntries([string]$text) {
    # 移除本腳本的區塊，以及 hosts 裡其他指定這三個網域的行（避免同一網域有兩個 IP 互相衝突）
    $text = [regex]::Replace($text, "(?ms)^$([regex]::Escape($Start)).*?^$([regex]::Escape($End))[^\n]*\n?", '')
    foreach ($n in $Names) {
        $text = [regex]::Replace($text, "(?m)^[ \t]*[0-9a-fA-F\.:]+[ \t]+$([regex]::Escape($n))[ \t]*\r?\n?", '')
    }
    return $text.TrimEnd() + "`r`n"
}

function Write-Hosts([string]$text) {
    if (-not (Test-Path $Backup)) { Copy-Item $HostsPath $Backup }
    for ($i = 0; $i -lt 5; $i++) {
        try { [IO.File]::WriteAllText($HostsPath, $text, [Text.Encoding]::ASCII); break }
        catch { if ($i -eq 4) { throw }; Start-Sleep -Milliseconds 300 }
    }
    ipconfig /flushdns | Out-Null
}

function Wait-Exit {
    if (-not $DryRun) { Write-Host ''; Read-Host '按 Enter 關閉' | Out-Null }
}

if ($Restore) {
    Write-Hosts (Remove-OurEntries ([IO.File]::ReadAllText($HostsPath)))
    Write-Host '已移除 MakerWorld 的 hosts 設定，恢復成一般 DNS。' -ForegroundColor Green
    Write-Host "（原始 hosts 備份在 $Backup）"
    Wait-Exit; exit
}

# 已知節點（2026-11 從台灣測得）：DNS 每次只回傳其中幾台，所以一併納入測試；連不上的會自動被淘汰
$KnownIps = @{
    'makerworld.com.cn'   = @('119.0.68.24', '124.225.84.76', '27.36.125.24', '122.190.152.204', '180.130.114.88', '116.162.25.49', '27.128.219.104', '42.236.124.72', '117.187.185.123', '117.41.247.204')
    'makerworld.bblmw.cn' = @('220.181.165.158')
    'public-cdn.bblmw.cn' = @('220.181.165.158')
}

function Get-Candidates([string]$name) {
    $set = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($ip in $KnownIps[$name]) { [void]$set.Add($ip) }
    # 目前 hosts 裡的設定也納入比較
    $pattern = "(?m)^[ \t]*([0-9\.]+)[ \t]+$([regex]::Escape($name))[ \t]*\r?$"
    foreach ($m in [regex]::Matches([IO.File]::ReadAllText($HostsPath), $pattern)) { [void]$set.Add($m.Groups[1].Value) }
    foreach ($s in $DnsServers) {
        try {
            Resolve-DnsName $name -Type A -Server $s -DnsOnly -QuickTimeout -ErrorAction Stop |
                Where-Object { $_.Type -eq 'A' } | ForEach-Object { [void]$set.Add($_.IPAddress) }
        } catch {}
    }
    return @($set)
}

function Test-Ips([string[]]$ips) {
    $res = @{}
    foreach ($ip in $ips) { $res[$ip] = New-Object 'System.Collections.Generic.List[double]' }
    for ($r = 0; $r -lt $Rounds; $r++) {
        $jobs = foreach ($ip in $ips) {
            $c = New-Object System.Net.Sockets.TcpClient
            [pscustomobject]@{ Ip = $ip; Client = $c; Sw = [Diagnostics.Stopwatch]::StartNew(); Task = $c.ConnectAsync($ip, 443) }
        }
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $pending = New-Object System.Collections.ArrayList
        $jobs | ForEach-Object { [void]$pending.Add($_) }
        while ($pending.Count -gt 0 -and $clock.ElapsedMilliseconds -lt $TimeoutMs) {
            foreach ($j in @($pending)) {
                if ($j.Task.IsCompleted) {
                    $ms = $j.Sw.Elapsed.TotalMilliseconds
                    if ($j.Task.Status -eq 'RanToCompletion') { $res[$j.Ip].Add($ms) } else { $res[$j.Ip].Add(-1) }
                    $pending.Remove($j)
                }
            }
            Start-Sleep -Milliseconds 5
        }
        foreach ($j in $pending) { $res[$j.Ip].Add(-1) }
        foreach ($j in $jobs) { $j.Client.Dispose() }
        Start-Sleep -Milliseconds 250
    }
    foreach ($ip in $ips) {
        $ok = @($res[$ip] | Where-Object { $_ -ge 0 })
        [pscustomobject]@{
            IP    = $ip
            Fails = $res[$ip].Count - $ok.Count
            AvgMs = if ($ok.Count) { [int](($ok | Measure-Object -Average).Average) } else { 99999 }
            MaxMs = if ($ok.Count) { [int](($ok | Measure-Object -Maximum).Maximum) } else { 99999 }
            Times = ($res[$ip] | ForEach-Object { if ($_ -lt 0) { 'X' } else { [int]$_ } }) -join ' '
        }
    }
}

$chosen = [ordered]@{}
foreach ($n in $Names) {
    Write-Host ''
    Write-Host "== $n" -ForegroundColor Cyan
    $ips = Get-Candidates $n
    if (-not $ips.Count) { Write-Host '  查不到任何伺服器，略過（將使用一般 DNS）' -ForegroundColor Yellow; continue }
    Write-Host "  找到 $($ips.Count) 台伺服器，測速中（每台 $Rounds 次）..."
    $ranked = Test-Ips $ips | Sort-Object Fails, AvgMs, MaxMs
    foreach ($r in $ranked) {
        $color = if ($r.Fails -gt 0) { 'Red' } elseif ($r -eq $ranked[0]) { 'Green' } else { 'Gray' }
        $avg = if ($r.AvgMs -eq 99999) { '--' } else { "$($r.AvgMs) ms" }
        Write-Host ('  {0,-16} 平均 {1,-8} 失敗 {2}   [{3}]' -f $r.IP, $avg, $r.Fails, $r.Times) -ForegroundColor $color
    }
    $best = $ranked[0]
    if ($best.Fails -ge $Rounds) { Write-Host '  全部連不上，略過（將使用一般 DNS）' -ForegroundColor Yellow; continue }
    $chosen[$n] = $best.IP
    Write-Host "  -> 選用 $($best.IP)" -ForegroundColor Green
}

if ($DryRun) { Write-Host ''; Write-Host '（DryRun：未修改 hosts）'; exit }

$text = Remove-OurEntries ([IO.File]::ReadAllText($HostsPath))
if ($chosen.Count) {
    $block = @($Start, "# written $(Get-Date -Format 'yyyy-MM-dd HH:mm') by makerworld-fastest.ps1")
    foreach ($k in $chosen.Keys) { $block += "$($chosen[$k])  $k" }
    $block += $End
    $text += ($block -join "`r`n") + "`r`n"
}
Write-Hosts $text
Write-Host ''
Write-Host '已更新 hosts 並清除 DNS 快取。' -ForegroundColor Green

if (-not $NoOpen) {
    # 透過 explorer 開啟，讓瀏覽器以一般權限（非管理員）執行
    Start-Process explorer.exe 'https://makerworld.com.cn'
    Write-Host '已打開 makerworld.com.cn。若 Chrome 之前已開過，可能要等約 1 分鐘新伺服器才會生效。'
}
Wait-Exit
