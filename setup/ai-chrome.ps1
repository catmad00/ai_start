# AI 전용 크롬 — 구글 계정 하나에 크롬 하나. 번호·색으로 구별하고, 띄울 때 지금 쓰는 창을 가리거나 뺏지 않는다.
#   -Count 2      번호 크롬을 2개까지 만들고 띄운다(이미 있으면 그대로 · 다시 돌려도 안전)
#   -Add          다음 번호 하나를 만들고 띄운다
#   -Start 3      3번을 띄운다(떠 있으면 작업표시줄 번호 아이콘만 다시 단다)
#   -List         목록
#   -Register -Dir <폴더> -Port <포트> [-Name 이름] [-Color '#2f80ed'] [-Flags '--a --b'] [-Number n] [-Kind ai]
#                 이미 있는 크롬 폴더에 번호를 붙인다(만들지도 띄우지도 않음) · 마지막 줄 NUMBER=n
#                 -Kind ai = 원래 쓰던 AI 크롬을 표로 옮길 때(번호표·테마 확장도 만듦) · 기본은 다른 프로그램이 띄우는 크롬
#   -Taskbar 3    떠 있는 3번 크롬의 창마다 작업표시줄 번호 아이콘을 단다
# 표: %LOCALAPPDATA%\ai_start\ai-chrome\profiles.json (이 PC 에만 · 이메일·비밀번호는 받지도 적지도 않는다)
#   이 스크립트는 돌 때마다 같은 자리(%LOCALAPPDATA%\ai_start\ai-chrome\ai-chrome.ps1)에 자기 사본을 둔다 — 다른 프로그램이 -Taskbar 로 부르는 곳
# 로그인은 각 크롬 창에서 사람이 직접 한다. 번호표 확장을 툴바에 붙이는 두 단계도 사람이 한다(끝에 안내).
param(
    [int]$Count = 0,
    [switch]$Add,
    [int]$Start = 0,
    [switch]$List,
    [switch]$Register,
    [string]$Dir = '',
    [int]$Port = 0,
    [string]$Name = '',
    [string]$Color = '',
    [string]$Flags = '',
    [int]$Number = 0,
    [ValidateSet('ai', 'app')][string]$Kind = 'app',
    [int]$Taskbar = 0
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$Root = Join-Path $env:LOCALAPPDATA 'ai_start\ai-chrome'
$Table = Join-Path $Root 'profiles.json'
$LockFile = Join-Path $Root 'profiles.lock'
$Stable = Join-Path $Root 'ai-chrome.ps1'
$Palette = @('#C62828', '#2E7D32', '#1565C0', '#6A1B9A', '#EF6C00', '#00838F', '#AD1457', '#4E342E', '#283593', '#558B2F')
# 가려지거나 최소화돼도 화면이 그려지고 타이머가 돌게(AI 가 뒤에서 조작) · 창 없이 켜서 포커스를 뺏지 않게
$AiFlags = '--no-first-run --no-default-browser-check --no-startup-window --disable-backgrounding-occluded-windows --disable-renderer-backgrounding --disable-background-timer-throttling'

function Write-TextNoBom([string]$Path, [string]$Text) {
    $d = Split-Path $Path -Parent
    if ($d -and -not (Test-Path $d)) { New-Item -ItemType Directory -Force $d | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
}

# 표 잠금 — 두 프로그램이 동시에 번호를 받아도 겹치지 않게(30초 넘은 잠금은 주인이 죽은 것으로 보고 지움)
function Lock-Table {
    if (-not (Test-Path $Root)) { New-Item -ItemType Directory -Force $Root | Out-Null }
    for ($i = 0; $i -lt 100; $i++) {
        try { return [IO.File]::Open($LockFile, 'CreateNew', 'Write', 'None') } catch {
            try { if (((Get-Date) - (Get-Item $LockFile).LastWriteTime).TotalSeconds -gt 30) { Remove-Item $LockFile -Force } } catch {}
            Start-Sleep -Milliseconds 100
        }
    }
    throw '번호 표를 다른 창이 쓰는 중입니다. 잠시 뒤 다시 해 주세요.'
}
function Unlock-Table($h) { $h.Close(); Remove-Item $LockFile -Force -ErrorAction SilentlyContinue }

function Read-Table {
    if (-not (Test-Path $Table)) { return @() }
    $raw = [System.IO.File]::ReadAllText($Table)
    if (-not $raw.Trim()) { return @() }
    return @(($raw | ConvertFrom-Json) | ForEach-Object { $_ })
}

function Save-Table($rows) {
    $sorted = @($rows | Sort-Object { [int]$_.n })
    Write-TextNoBom $Table (ConvertTo-Json -InputObject $sorted -Depth 4)
}

function Find-Chrome {
    foreach ($c in @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe")) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    throw '크롬(Google Chrome)이 없습니다. 먼저 크롬을 설치해 주세요.'
}

function Get-Version([int]$P) {
    try { return (Invoke-WebRequest -UseBasicParsing -TimeoutSec 2 "http://127.0.0.1:$P/json/version").Content | ConvertFrom-Json } catch { return $null }
}

function Get-ChromeProc([int]$P) {
    Get-CimInstance Win32_Process -Filter "Name='chrome.exe'" | Where-Object { $_.CommandLine -match "--remote-debugging-port=$P(\D|$)" -and $_.CommandLine -notmatch '--type=' } | Select-Object -First 1
}

function Get-FreePort($rows) {
    $used = @($rows | ForEach-Object { [int]$_.port })
    $listen = @()
    try { $listen = @(Get-NetTCPConnection -State Listen -ErrorAction Stop | ForEach-Object { [int]$_.LocalPort }) } catch {}
    $p = 9230
    while ($used -contains $p -or $listen -contains $p) { $p++ }
    return $p
}

# 색 바탕 흰 숫자(아래 작은 글자) 그림
function New-NumberBitmap([int]$Size, [int]$N, [string]$Hex, [string]$Label) {
    Add-Type -AssemblyName System.Drawing
    $bmp = New-Object System.Drawing.Bitmap $Size, $Size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
    $r = [Math]::Max(4, [int]($Size * 0.36)); $e = $Size - 1
    $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
    $gp.AddArc(0, 0, $r, $r, 180, 90); $gp.AddArc($e - $r, 0, $r, $r, 270, 90); $gp.AddArc($e - $r, $e - $r, $r, $r, 0, 90); $gp.AddArc(0, $e - $r, $r, $r, 90, 90); $gp.CloseFigure()
    $g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml($Hex))), $gp)
    $sf = New-Object System.Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
    $numBox = if ($Label) { New-Object System.Drawing.RectangleF 0, 0, $Size, ($Size * 0.78) } else { New-Object System.Drawing.RectangleF 0, 0, $Size, $Size }
    $font = New-Object System.Drawing.Font('Segoe UI', [float]($Size * $(if ("$N".Length -gt 1) { 0.5 } else { 0.66 })), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString("$N", $font, [System.Drawing.Brushes]::White, $numBox, $sf)
    if ($Label) {
        $small = New-Object System.Drawing.Font('Segoe UI', [float]($Size * 0.17), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $g.DrawString($Label, $small, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF 0, ($Size * 0.7), $Size, ($Size * 0.28)), $sf)
    }
    $g.Dispose()
    return $bmp
}

function Save-Png($bmp, [string]$Path) {
    $d = Split-Path $Path -Parent
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Force $d | Out-Null }
    $bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
}

# 아이콘(.ico) — 256 PNG 한 장을 담는다
function Save-Ico($bmp, [string]$Path) {
    $ms = New-Object IO.MemoryStream; $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $png = $ms.ToArray()
    $d = Split-Path $Path -Parent
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Force $d | Out-Null }
    $fs = [IO.File]::Create($Path); $w = New-Object IO.BinaryWriter $fs
    $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]1)
    $w.Write([byte]0); $w.Write([byte]0); $w.Write([byte]0); $w.Write([byte]0); $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$png.Length); $w.Write([uint32]22)
    $w.Write($png); $w.Close()
}

function Get-Assets($row) { Join-Path $Root ([string]$row.n) }
# 창 제목·작업표시줄 이름 — AI 크롬은 이름에 번호가 있고, 다른 프로그램 크롬은 앞에 번호를 붙인다
function Get-Title($row) { if ($row.kind -eq 'ai') { "[$($row.name)]" } else { "[$($row.n) $($row.name)]" } }

function Get-Rgb([string]$Hex) { $v = [Convert]::ToInt32($Hex.TrimStart('#'), 16); return @((($v -shr 16) -band 255), (($v -shr 8) -band 255), ($v -band 255)) }
function Get-Mix($c, $t, [double]$a) { return @(0, 1, 2 | ForEach-Object { [int][Math]::Round($c[$_] + ($t[$_] - $c[$_]) * $a) }) }

# 번호 아이콘 + (AI 크롬만) 번호표 확장·단색 테마 확장 — 같은 번호·색이면 같은 파일이라 다시 만들어도 안전
function Write-Assets($row) {
    $a = Get-Assets $row
    $label = if ($row.kind -eq 'ai') { 'AI' } else { '' }
    Save-Ico (New-NumberBitmap 256 ([int]$row.n) $row.color $label) (Join-Path $a 'icon.ico')
    if ($row.kind -ne 'ai') { return }
    $icons = [ordered]@{}
    foreach ($s in 16, 32, 48, 128) {
        Save-Png (New-NumberBitmap $s ([int]$row.n) $row.color '') (Join-Path $a "badge\icons\$s.png")
        $icons["$s"] = "icons/$s.png"
    }
    $manifest = [ordered]@{ manifest_version = 3; name = $row.name; version = '1.0'; description = "$($row.name) number badge"; icons = $icons; action = [ordered]@{ default_icon = $icons; default_title = $row.name } }
    Write-TextNoBom (Join-Path $a 'badge\manifest.json') (ConvertTo-Json -InputObject $manifest -Depth 4)
    # 단색 테마 — 그림 없이 색만(탭 제목이 가려지지 않게) · 크롬 설정의 색 값(Preferences)은 크롬이 첫 실행에 지워 버려 확장으로 넣는다
    $c = Get-Rgb $row.color; $dark = Get-Mix $c @(0, 0, 0) 0.25
    $colors = [ordered]@{ frame = $c; frame_inactive = $dark; toolbar = (Get-Mix $c @(255, 255, 255) 0.85); tab_text = @(0, 0, 0); tab_background_text = @(255, 255, 255); tab_background_text_inactive = @(235, 235, 235); bookmark_text = @(0, 0, 0); ntp_background = @(255, 255, 255); toolbar_button_icon = $dark; omnibox_background = @(255, 255, 255); omnibox_text = @(0, 0, 0) }
    $theme = [ordered]@{ manifest_version = 3; name = "$($row.name) theme"; version = '1.0'; theme = [ordered]@{ colors = $colors } }
    Write-TextNoBom (Join-Path $a 'theme\manifest.json') (ConvertTo-Json -InputObject $theme -Depth 5 -Compress)
}

# 새 프로필에만(로그인 전) — 프로필 이름. 쓰던 프로필은 건드리지 않는다
function Initialize-Profile($row) {
    $ls = Join-Path $row.dir 'Local State'; $pf = Join-Path $row.dir 'Default\Preferences'
    if ((Test-Path $ls) -or (Test-Path $pf)) { return }
    Write-TextNoBom $ls (ConvertTo-Json -Depth 6 -InputObject @{ profile = @{ info_cache = @{ Default = @{ name = $row.name; is_using_default_name = $false } } } })
    Write-TextNoBom $pf (ConvertTo-Json -Depth 6 -InputObject @{ profile = @{ name = $row.name; using_default_name = $false } })
}

function New-AiRow($rows) {
    $n = 1; while (@($rows | Where-Object { [int]$_.n -eq $n }).Count) { $n++ }
    $row = [pscustomobject]@{ n = $n; kind = 'ai'; name = "AI $n"; dir = (Join-Path $Root "profile-$n"); port = (Get-FreePort $rows); color = $Palette[($n - 1) % $Palette.Count]; flags = $AiFlags }
    Write-Assets $row
    Initialize-Profile $row
    return $row
}

Add-Type -TypeDefinition @"
using System; using System.Text; using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential, Pack = 4)] public struct AcPKEY { public Guid f; public uint p; }
[StructLayout(LayoutKind.Explicit)] public struct AcPV { [FieldOffset(0)] public ushort vt; [FieldOffset(8)] public IntPtr p; }
[ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface AcIPStore { int GetCount(out uint c); int GetAt(uint i, out AcPKEY k); int GetValue(ref AcPKEY k, out AcPV v); int SetValue(ref AcPKEY k, ref AcPV v); int Commit(); }
public static class AcTaskbar {
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern int GetWindowTextLength(IntPtr h);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("shell32.dll")] static extern int SHGetPropertyStoreForWindow(IntPtr h, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out AcIPStore ps);
  static void Set(AcIPStore ps, uint id, string val) {
    var k = new AcPKEY(); k.f = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"); k.p = id;
    var v = new AcPV(); v.vt = 31; v.p = Marshal.StringToCoTaskMemUni(val); ps.SetValue(ref k, ref v);
  }
  public static int Apply(uint pid, string appId, string icon, string name, string cmd) {
    int n = 0;
    EnumWindows((h, l) => {
      uint wp; GetWindowThreadProcessId(h, out wp);
      var c = new StringBuilder(64); GetClassName(h, c, 64);
      if (wp == pid && c.ToString() == "Chrome_WidgetWin_1" && IsWindowVisible(h) && GetWindowTextLength(h) > 0) {
        var iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"); AcIPStore ps;
        if (SHGetPropertyStoreForWindow(h, ref iid, out ps) == 0) {
          Set(ps, 2, cmd); Set(ps, 3, icon); Set(ps, 4, name); Set(ps, 5, appId); ps.Commit();
          Marshal.ReleaseComObject(ps); n++;
        }
      }
      return true; }, IntPtr.Zero);
    return n;
  }
}
"@

# 작업표시줄 — 창마다 따로 묶는 이름(AppUserModelID)과 번호 아이콘을 단다(고정하지 않아도 번호 단추로 뜸)
function Set-TaskbarIcon($row) {
    $proc = Get-ChromeProc ([int]$row.port)
    if (-not $proc) { return 0 }
    $icon = Join-Path (Get-Assets $row) 'icon.ico'
    if (-not (Test-Path $icon)) { Write-Assets $row }
    # 다시 열기 명령은 짧게(긴 명령줄은 Windows 가 거절)
    $cmd = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Stable`" -Start $($row.n)"
    return [AcTaskbar]::Apply([uint32]$proc.ProcessId, "AIStart.Chrome.$($row.n)", "$icon,0", (Get-Title $row).Trim('[', ']'), $cmd)
}

function Send-Cdp([string]$wsUrl, [string]$json) {
    $ws = New-Object System.Net.WebSockets.ClientWebSocket
    $ct = [System.Threading.CancellationToken]::None
    $ws.ConnectAsync([Uri]$wsUrl, $ct).Wait()
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $ws.SendAsync((New-Object System.ArraySegment[byte] -ArgumentList @(, $bytes)), [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $ct).Wait()
    $buf = New-Object byte[] 8192
    [void]$ws.ReceiveAsync((New-Object System.ArraySegment[byte] -ArgumentList @(, $buf)), $ct).Result
    $ws.Dispose()
}

# 띄우기 — 창 없이 켠 뒤 최소화 창 하나만(지금 쓰는 창의 포커스를 뺏지 않음) · 떠 있으면 아이콘만 다시
function Start-Row($row) {
    $p = [int]$row.port
    if (Get-Version $p) {
        $proc = Get-ChromeProc $p
        if ($proc -and $proc.CommandLine -notlike "*$($row.dir)*") { Write-Host "$($row.n)번: 포트 $p 를 다른 크롬이 쓰고 있습니다 — 건너뜁니다."; return }
        $c = Set-TaskbarIcon $row
        Write-Host "$($row.n)번 [$($row.name)] 이미 떠 있음(포트 $p · 작업표시줄 창 $c 개)"
        return
    }
    if (-not (Test-Path $row.dir)) { New-Item -ItemType Directory -Force $row.dir | Out-Null }
    $argList = @("--remote-debugging-port=$p", "--user-data-dir=`"$($row.dir)`"", "--window-name=`"$(Get-Title $row)`"") + @("$($row.flags)" -split '\s+' | Where-Object { $_ })
    Start-Process -FilePath (Find-Chrome) -ArgumentList $argList -WindowStyle Minimized
    $v = $null
    for ($i = 0; $i -lt 40 -and -not $v; $i++) { Start-Sleep -Milliseconds 500; $v = Get-Version $p }
    if (-not $v) { throw "$($row.n)번 크롬이 켜졌지만 포트 $p 가 응답하지 않습니다." }
    Send-Cdp $v.webSocketDebuggerUrl '{"id":1,"method":"Target.createTarget","params":{"url":"chrome://newtab","newWindow":true,"background":true,"windowState":"minimized"}}'
    $c = 0
    for ($i = 0; $i -lt 10 -and $c -eq 0; $i++) { Start-Sleep -Milliseconds 500; $c = Set-TaskbarIcon $row }
    Write-Host "$($row.n)번 [$($row.name)] 최소화로 띄움(포트 $p · 작업표시줄 창 $c 개)"
}

function Show-List($rows) {
    $rows | Sort-Object { [int]$_.n } | ForEach-Object {
        [pscustomobject]@{ '번호' = $_.n; '이름' = $_.name; '종류' = $(if ($_.kind -eq 'ai') { 'AI 크롬' } else { '다른 프로그램' }); '포트' = $_.port; '떠 있음' = $(if (Get-Version ([int]$_.port)) { '예' } else { '' }); '폴더' = $_.dir }
    } | Format-Table -AutoSize | Out-String | Write-Host
}

function Show-HandSteps($made) {
    if (-not $made.Count) { return }
    Write-Host ''
    Write-Host '사람이 할 일(새로 만든 크롬마다 한 번):'
    Write-Host '  1) 그 크롬 주소창에 chrome://extensions → 오른쪽 위 «개발자 모드» 켜기 → [압축해제된 확장 프로그램 로드]를 두 번 눌러 아래 두 폴더(색 테마·번호)를 차례로 고르기'
    foreach ($r in $made) { Write-Host "       $($r.n)번: $(Join-Path (Get-Assets $r) 'theme')  ,  $(Join-Path (Get-Assets $r) 'badge')" }
    Write-Host '  2) 오른쪽 위 퍼즐 단추 → 번호 확장의 핀을 눌러 툴바에 고정'
    Write-Host '  3) 그다음 구글 로그인. «동기화 사용» 화면에서 [설정]/맞춤설정으로 들어가 «확장 프로그램»·«테마» 동기화를 끈다(안 끄면 원래 크롬 색까지 바뀜)'
}

# 자기 사본을 같은 자리에(내용이 다를 때만)
if (-not (Test-Path $Root)) { New-Item -ItemType Directory -Force $Root | Out-Null }
if ($PSCommandPath -and $PSCommandPath -ne $Stable) {
    $me = [IO.File]::ReadAllBytes($PSCommandPath)
    $old = if (Test-Path $Stable) { [IO.File]::ReadAllBytes($Stable) } else { $null }
    if (-not $old -or [Convert]::ToBase64String($old) -ne [Convert]::ToBase64String($me)) { [IO.File]::WriteAllBytes($Stable, $me) }
}

$rows = @(Read-Table)

if ($Register) {
    $lock = Lock-Table
    try {
    $rows = @(Read-Table)
    if (-not $Dir -or -not $Port) { throw '-Register 에는 -Dir 와 -Port 가 필요합니다.' }
    $full = [IO.Path]::GetFullPath($Dir)
    $hit = @($rows | Where-Object { $_.dir -and ([IO.Path]::GetFullPath($_.dir)).ToLower() -eq $full.ToLower() }) | Select-Object -First 1
    if ($hit) {
        $changed = $false
        if ($Name -and $hit.name -ne $Name) { $hit.name = $Name; $changed = $true }
        if ($Color -and $hit.color -ne $Color) { $hit.color = $Color; $changed = $true }
        if ([int]$hit.port -ne $Port) { $hit.port = $Port; $changed = $true }
        if ($Flags -and $hit.flags -ne $Flags) { $hit.flags = $Flags; $changed = $true }
        if ($changed) { Save-Table $rows; Write-Assets $hit }
        Write-Output "NUMBER=$($hit.n)"; return
    }
    $n = $Number
    if ($n -lt 1) { $n = 1; while (@($rows | Where-Object { [int]$_.n -eq $n }).Count) { $n++ } }
    elseif (@($rows | Where-Object { [int]$_.n -eq $n }).Count) { throw "$n 번은 이미 다른 크롬이 씁니다." }
    $row = [pscustomobject]@{ n = $n; kind = $Kind; name = $(if ($Name) { $Name } else { "Chrome $n" }); dir = $full; port = $Port; color = $(if ($Color) { $Color } else { $Palette[($n - 1) % $Palette.Count] }); flags = $(if ($Flags) { $Flags } elseif ($Kind -eq 'ai') { $AiFlags } else { '' }) }
    Write-Assets $row
    Save-Table (@($rows) + $row)
    Write-Output "NUMBER=$n"
    } finally { Unlock-Table $lock }
    exit 0
}

if ($Taskbar) {
    $row = @($rows | Where-Object { [int]$_.n -eq $Taskbar }) | Select-Object -First 1
    if (-not $row) { throw "$Taskbar 번이 표에 없습니다." }
    Write-Output (Set-TaskbarIcon $row); exit 0
}

if ($List) { Show-List $rows; exit 0 }

$made = @()
if ($Count -gt 0) {
    $lock = Lock-Table
    try {
    $rows = @(Read-Table)
    while (@($rows | Where-Object { $_.kind -eq 'ai' }).Count -lt $Count) { $r = New-AiRow $rows; $rows = @($rows) + $r; $made += $r }
    if ($made.Count) { Save-Table $rows }
    } finally { Unlock-Table $lock }
    foreach ($r in @($rows | Where-Object { $_.kind -eq 'ai' } | Sort-Object { [int]$_.n } | Select-Object -First $Count)) { Start-Row $r }
} elseif ($Add) {
    $lock = Lock-Table
    try { $rows = @(Read-Table); $r = New-AiRow $rows; $rows = @($rows) + $r; $made += $r; Save-Table $rows } finally { Unlock-Table $lock }
    Start-Row $r
} elseif ($Start) {
    $r = @($rows | Where-Object { [int]$_.n -eq $Start }) | Select-Object -First 1
    if (-not $r) { throw "$Start 번이 없습니다. -List 로 목록을 보세요." }
    Start-Row $r
} else {
    Write-Host '쓰는 법: -Count 2 · -Add · -Start 3 · -List'
    exit 1
}
Show-List $rows
Show-HandSteps $made
