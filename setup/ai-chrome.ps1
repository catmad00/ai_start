# AI 전용 크롬 — 구글 계정 하나에 크롬 하나. 번호로 구별하고(작업표시줄 번호 아이콘 + 프로필 이름 «번호 이름» + 첫 창 제목 + 크롬 내장 색), 띄울 때 지금 쓰는 창을 가리거나 뺏지 않는다.
#   색: 번호마다 크롬 «맞춤설정»의 내장 색 하나(밝은 화면에선 연한 틴트) · 작업표시줄 아이콘은 그 색 견본의 진한 쪽 — 확장 없이, 사람 손 없이(12-09)
#   -Count 2      번호 크롬을 2개까지 만들고 띄운다(이미 있으면 그대로 · 다시 돌려도 안전)
#   -Add          다음 번호 하나를 만들고 띄운다
#   -Start 3      3번을 띄운다(떠 있으면 작업표시줄 번호 아이콘만 다시 단다)
#   -List         목록
#   -Register -Dir <폴더> -Port <포트> [-Name 이름] [-Flags '--a --b'] [-Number n] [-Kind ai]
#                 이미 있는 크롬 폴더에 번호를 붙인다(만들지도 띄우지도 않음) · 마지막 줄 NUMBER=n
#                 -Kind ai = 원래 쓰던 AI 크롬을 표로 옮길 때 · 기본은 다른 프로그램이 띄우는 크롬
#   -Taskbar 3    떠 있는 3번 크롬의 창마다 작업표시줄 번호 아이콘을 단다
#   -Paint 3      떠 있는 3번 크롬에 번호 색을 칠한다(이미 칠했으면 그대로 · 처음 띄울 때 자동) · 못 칠해도 경고만
# 표: %LOCALAPPDATA%\ai_start\ai-chrome\profiles.json (이 PC 에만 · 이메일·비밀번호는 받지도 적지도 않는다)
#   이 스크립트는 돌 때마다 같은 자리(%LOCALAPPDATA%\ai_start\ai-chrome\ai-chrome.ps1)에 자기 사본을 둔다 — 다른 프로그램이 -Taskbar 로 부르는 곳
# 사람이 할 일은 각 크롬 창에서 구글 로그인 하나뿐이다.
param(
    [int]$Count = 0,
    [switch]$Add,
    [int]$Start = 0,
    [switch]$List,
    [switch]$Register,
    [string]$Dir = '',
    [int]$Port = 0,
    [string]$Name = '',
    [string]$Flags = '',
    [int]$Number = 0,
    [ValidateSet('ai', 'app')][string]$Kind = 'app',
    [int]$Taskbar = 0,
    [int]$Paint = 0
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$Root = Join-Path $env:LOCALAPPDATA 'ai_start\ai-chrome'
$Table = Join-Path $Root 'profiles.json'
$LockFile = Join-Path $Root 'profiles.lock'
$Stable = Join-Path $Root 'ai-chrome.ps1'
# 번호 색 — 크롬 «맞춤설정» 내장 색(크롬 158 견본 그대로: seed·variant) · icon = 견본의 진한 쪽(작업표시줄 아이콘 바탕)
$Swatches = @(
    @{ name = '로즈'; seed = 'f3b2be'; v = 1; icon = '#924759' }, @{ name = '녹색'; seed = '00ff00'; v = 1; icon = '#3b6930' },
    @{ name = '파란색'; seed = '8cabe4'; v = 1; icon = '#3a5e98' }, @{ name = '보라색'; seed = 'e5d5fc'; v = 1; icon = '#6a5294' },
    @{ name = '주황색'; seed = 'ff8000'; v = 1; icon = '#8e4e1c' }, @{ name = '아쿠아'; seed = '26a69a'; v = 1; icon = '#006a62' },
    @{ name = '시트론'; seed = 'fadf73'; v = 1; icon = '#6f5d00' }, @{ name = '푸크시아'; seed = 'ff00ff'; v = 1; icon = '#834a7d' },
    @{ name = '비리디언'; seed = '87ba81'; v = 2; icon = '#566253' }, @{ name = '애프리콧'; seed = 'fcdbc9'; v = 2; icon = '#705a4d' },
    @{ name = '시원한 회색'; seed = '8cabe4'; v = 2; icon = '#525f77' }, @{ name = '분홍색'; seed = 'f3b2be'; v = 2; icon = '#70585c' },
    @{ name = '그레이'; seed = '888888'; v = 2; icon = '#516164' })
function Get-Swatch([int]$n) { $Swatches[($n - 1) % $Swatches.Count] }
function Get-Mark([int]$n) { $sw = Get-Swatch $n; "$($sw.seed)/$($sw.v)" }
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

# 색 바탕 흰 숫자 그림(작업표시줄 아이콘)
function New-NumberBitmap([int]$Size, [int]$N, [string]$Hex) {
    Add-Type -AssemblyName System.Drawing
    $bmp = New-Object System.Drawing.Bitmap $Size, $Size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
    $r = [Math]::Max(4, [int]($Size * 0.36)); $e = $Size - 1
    $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
    $gp.AddArc(0, 0, $r, $r, 180, 90); $gp.AddArc($e - $r, 0, $r, $r, 270, 90); $gp.AddArc($e - $r, $e - $r, $r, $r, 0, 90); $gp.AddArc(0, $e - $r, $r, $r, 90, 90); $gp.CloseFigure()
    $g.FillPath((New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml($Hex))), $gp)
    $sf = New-Object System.Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
    $numBox = New-Object System.Drawing.RectangleF 0, 0, $Size, $Size
    $font = New-Object System.Drawing.Font('Segoe UI', [float]($Size * $(if ("$N".Length -gt 1) { 0.5 } else { 0.66 })), [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString("$N", $font, [System.Drawing.Brushes]::White, $numBox, $sf)
    $g.Dispose()
    return $bmp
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
# 프로필 이름·작업표시줄 이름 «번호 이름» · 첫 창 제목은 [번호 이름]
function Get-Label($row) { "$($row.n) $($row.name)" }
function Get-Title($row) { "[$(Get-Label $row)]" }

# 작업표시줄 번호 아이콘 — 같은 번호·색이면 같은 파일이라 다시 만들어도 안전
#   파일 이름에 색을 넣는다 — 윈도가 같은 경로의 아이콘을 기억해 색을 바꿔도 옛 그림이 남아서
function Get-IconPath($row) { Join-Path (Get-Assets $row) "icon-$(([string]$row.color).TrimStart('#')).ico" }
function Write-Assets($row) {
    $icon = Get-IconPath $row
    Get-ChildItem (Get-Assets $row) -Filter 'icon*.ico' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -ne $icon } | Remove-Item -Force -ErrorAction SilentlyContinue
    Save-Ico (New-NumberBitmap 256 ([int]$row.n) $row.color) $icon
}

# 프로필 이름 «번호 이름»(툴바 프로필 단추) — 크롬이 꺼져 있을 때만(켜진 크롬은 끌 때 자기 값으로 덮음) · 다른 설정은 그대로
#   파일이 있는데 못 읽으면 건드리지 않는다(없을 때만 새로)
function Set-ProfileName($row) {
    $lock = Join-Path $row.dir 'lockfile'
    if (Test-Path $lock) { try { Remove-Item $lock -Force -ErrorAction Stop } catch { return } }
    Add-Type -AssemblyName System.Web.Extensions
    $js = New-Object System.Web.Script.Serialization.JavaScriptSerializer
    $js.MaxJsonLength = [int]::MaxValue; $js.RecursionLimit = 1000
    $nm = Get-Label $row
    foreach ($f in @(@{ path = (Join-Path $row.dir 'Local State'); ls = $true }, @{ path = (Join-Path $row.dir 'Default\Preferences'); ls = $false })) {
        $o = $null
        if (Test-Path $f.path) {
            try { $o = $js.DeserializeObject([IO.File]::ReadAllText($f.path)) } catch { return }
            if ($o -isnot [Collections.Generic.Dictionary[string, object]]) { return }
        } else { $o = [Collections.Generic.Dictionary[string, object]]::new() }
        $node = $o
        $keys = if ($f.ls) { @('profile', 'info_cache', 'Default') } else { @('profile') }
        foreach ($k in $keys) {
            if (-not $node.ContainsKey($k) -or $node[$k] -isnot [Collections.Generic.Dictionary[string, object]]) { $node[$k] = [Collections.Generic.Dictionary[string, object]]::new() }
            $node = $node[$k]
        }
        $node['name'] = $nm
        if ($f.ls) { $node['is_using_default_name'] = $false } else { $node['using_default_name'] = $false }
        Write-TextNoBom $f.path ($js.Serialize($o))
    }
}

function New-AiRow($rows) {
    $n = 1; while (@($rows | Where-Object { [int]$_.n -eq $n }).Count) { $n++ }
    $row = [pscustomobject]@{ n = $n; kind = 'ai'; name = 'AI'; dir = (Join-Path $Root "profile-$n"); port = (Get-FreePort $rows); color = (Get-Swatch $n).icon; flags = $AiFlags }
    Write-Assets $row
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
    $icon = Get-IconPath $row
    if (-not (Test-Path $icon)) { Write-Assets $row }
    # 다시 열기 명령은 짧게(긴 명령줄은 Windows 가 거절)
    $cmd = "powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Stable`" -Start $($row.n)"
    return [AcTaskbar]::Apply([uint32]$proc.ProcessId, "AIStart.Chrome.$($row.n)", "$icon,0", (Get-Label $row), $cmd)
}

function Open-Cdp([string]$wsUrl) {
    $ws = New-Object System.Net.WebSockets.ClientWebSocket
    if (-not $ws.ConnectAsync([Uri]$wsUrl, [System.Threading.CancellationToken]::None).Wait(5000)) { throw 'CDP 연결 시간 초과' }
    return $ws
}
# 명령 하나 보내고 같은 id 의 답을 기다린다(사이에 오는 이벤트는 버림)
function Invoke-Cdp($ws, [int]$Id, [string]$Method, $Params = @{}, [int]$TimeoutMs = 15000) {
    $ct = [System.Threading.CancellationToken]::None
    $bytes = [System.Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -Compress -Depth 6 -InputObject @{ id = $Id; method = $Method; params = $Params }))
    $ws.SendAsync((New-Object System.ArraySegment[byte] -ArgumentList @(, $bytes)), [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $ct).Wait()
    $until = (Get-Date).AddMilliseconds($TimeoutMs)
    $buf = New-Object byte[] 65536
    while ((Get-Date) -lt $until) {
        $ms = New-Object IO.MemoryStream
        do {
            $t = $ws.ReceiveAsync((New-Object System.ArraySegment[byte] -ArgumentList @(, $buf)), $ct)
            if (-not $t.Wait([int][Math]::Max(1, ($until - (Get-Date)).TotalMilliseconds))) { throw "CDP $Method 답 없음" }
            $ms.Write($buf, 0, $t.Result.Count)
        } while (-not $t.Result.EndOfMessage)
        $m = [System.Text.Encoding]::UTF8.GetString($ms.ToArray()) | ConvertFrom-Json
        if ($m.id -eq $Id) { return $m }
    }
    throw "CDP $Method 답 없음"
}

# 번호 색 칠하기 — 크롬 «맞춤설정» 화면을 최소화 창으로 열고 내장 색 고르기(사람이 누르는 것과 같은 길)를 부른 뒤 그 창만 닫는다
#   크롬이 자기 설정에 저장한다(파일에 미리 쓴 색은 크롬이 지움 — 그래서 떠 있을 때 칠함) · 칠하면 표에 painted 표시 · 못 칠해도 경고만
function Paint-Row($row) {
    $mark = Get-Mark ([int]$row.n)
    if ($row.painted -eq $mark) { return $true }
    $ver = Get-Version ([int]$row.port)
    if (-not $ver) { return $false }
    $sw = Get-Swatch ([int]$row.n)
    $ok = $false
    try {
        $b = Open-Cdp $ver.webSocketDebuggerUrl
        try {
            $tid = (Invoke-Cdp $b 1 'Target.createTarget' @{ url = 'chrome://customize-chrome-side-panel.top-chrome'; newWindow = $true; background = $true; windowState = 'minimized' }).result.targetId
            try {
                Start-Sleep -Milliseconds 1500
                $pg = Open-Cdp "ws://127.0.0.1:$($row.port)/devtools/page/$tid"
                $js = "(async()=>{for(let i=0;i<30;i++){let pk;const w=(n)=>{for(const e of n.querySelectorAll('*')){if(e.tagName==='CR-THEME-COLOR-PICKER')pk=e;if(e.shadowRoot)w(e.shadowRoot)}};w(document);if(pk&&pk.handler_){pk.handler_.setSeedColor({value:(0xff000000|0x$($sw.seed))|0},$($sw.v));await new Promise(r=>setTimeout(r,1000));return 'ok'}await new Promise(r=>setTimeout(r,300))}return 'no picker'})()"
                $r = Invoke-Cdp $pg 1 'Runtime.evaluate' @{ expression = $js; awaitPromise = $true; returnByValue = $true }
                $pg.Dispose()
                $ok = ($r.result.result.value -eq 'ok')
                if (-not $ok) { Write-Host "$($row.n)번 색 칠하기 실패: $($r.result.result.value)" }
            } finally { [void](Invoke-Cdp $b 2 'Target.closeTarget' @{ targetId = $tid }) }
        } finally { $b.Dispose() }
    } catch { Write-Host "$($row.n)번 색 칠하기 실패(작업은 그대로): $($_.Exception.Message)" }
    if (-not $ok) { return $false }
    $lock = Lock-Table
    try {
        $all = @(Read-Table)
        foreach ($x in $all) { if ([int]$x.n -eq [int]$row.n) { $x | Add-Member -NotePropertyName painted -NotePropertyValue $mark -Force } }
        Save-Table $all
    } finally { Unlock-Table $lock }
    Write-Host "$($row.n)번 색: $($sw.name)"
    return $true
}

# 띄우기 — 창 없이 켠 뒤 최소화 창 하나만(지금 쓰는 창의 포커스를 뺏지 않음) · 떠 있으면 아이콘만 다시
function Start-Row($row) {
    $p = [int]$row.port
    if (Get-Version $p) {
        $proc = Get-ChromeProc $p
        if ($proc -and $proc.CommandLine -notlike "*$($row.dir)*") { Write-Host "$($row.n)번: 포트 $p 를 다른 크롬이 쓰고 있습니다 — 건너뜁니다."; return }
        $c = Set-TaskbarIcon $row
        Write-Host "$($row.n)번 [$(Get-Label $row)] 이미 떠 있음(포트 $p · 작업표시줄 창 $c 개)"
        [void](Paint-Row $row)
        return
    }
    if (-not (Test-Path $row.dir)) { New-Item -ItemType Directory -Force $row.dir | Out-Null }
    Set-ProfileName $row
    $argList = @("--remote-debugging-port=$p", "--user-data-dir=`"$($row.dir)`"", "--window-name=`"$(Get-Title $row)`"") + @("$($row.flags)" -split '\s+' | Where-Object { $_ })
    Start-Process -FilePath (Find-Chrome) -ArgumentList $argList -WindowStyle Minimized
    $v = $null
    for ($i = 0; $i -lt 40 -and -not $v; $i++) { Start-Sleep -Milliseconds 500; $v = Get-Version $p }
    if (-not $v) { throw "$($row.n)번 크롬이 켜졌지만 포트 $p 가 응답하지 않습니다." }
    $b = Open-Cdp $v.webSocketDebuggerUrl
    try { [void](Invoke-Cdp $b 1 'Target.createTarget' @{ url = 'chrome://newtab'; newWindow = $true; background = $true; windowState = 'minimized' }) } finally { $b.Dispose() }
    $c = 0
    for ($i = 0; $i -lt 10 -and $c -eq 0; $i++) { Start-Sleep -Milliseconds 500; $c = Set-TaskbarIcon $row }
    Write-Host "$($row.n)번 [$(Get-Label $row)] 최소화로 띄움(포트 $p · 작업표시줄 창 $c 개)"
    [void](Paint-Row $row)
}

function Show-List($rows) {
    $rows | Sort-Object { [int]$_.n } | ForEach-Object {
        [pscustomobject]@{ '번호' = $_.n; '이름' = $_.name; '종류' = $(if ($_.kind -eq 'ai') { 'AI 크롬' } else { '다른 프로그램' }); '포트' = $_.port; '떠 있음' = $(if (Get-Version ([int]$_.port)) { '예' } else { '' }); '폴더' = $_.dir }
    } | Format-Table -AutoSize | Out-String | Write-Host
}

function Show-HandSteps($made) {
    if (-not $made.Count) { return }
    Write-Host ''
    Write-Host "사람이 할 일: 새로 만든 크롬($(@($made | ForEach-Object { "$($_.n)번" }) -join ', '))을 작업표시줄 번호 아이콘에서 열고 구글 로그인만 하면 됩니다(«동기화 사용»은 [취소] — 켜면 평소 크롬 색·확장이 섞임)."
}

# 자기 사본을 같은 자리에(내용이 다를 때만)
if (-not (Test-Path $Root)) { New-Item -ItemType Directory -Force $Root | Out-Null }
if ($PSCommandPath -and $PSCommandPath -ne $Stable) {
    $me = [IO.File]::ReadAllBytes($PSCommandPath)
    $old = if (Test-Path $Stable) { [IO.File]::ReadAllBytes($Stable) } else { $null }
    if (-not $old -or [Convert]::ToBase64String($old) -ne [Convert]::ToBase64String($me)) { [IO.File]::WriteAllBytes($Stable, $me) }
}

$rows = @(Read-Table)

# 색 칸 맞추기 — 번호 색(내장 색 견본의 진한 쪽)과 다르면 고치고 아이콘을 다시 만든다(옛 표·옛 색 옮김)
if (@($rows | Where-Object { $_.color -ne (Get-Swatch ([int]$_.n)).icon }).Count) {
    $lock = Lock-Table
    try {
        $rows = @(Read-Table)
        foreach ($x in $rows) { $want = (Get-Swatch ([int]$x.n)).icon; if ($x.color -ne $want) { $x.color = $want; Write-Assets $x } }
        Save-Table $rows
    } finally { Unlock-Table $lock }
}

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
        if ([int]$hit.port -ne $Port) { $hit.port = $Port; $changed = $true }
        if ($Flags -and $hit.flags -ne $Flags) { $hit.flags = $Flags; $changed = $true }
        if ($changed) { Save-Table $rows; Write-Assets $hit }
        Write-Output "NUMBER=$($hit.n)"; return
    }
    $n = $Number
    if ($n -lt 1) { $n = 1; while (@($rows | Where-Object { [int]$_.n -eq $n }).Count) { $n++ } }
    elseif (@($rows | Where-Object { [int]$_.n -eq $n }).Count) { throw "$n 번은 이미 다른 크롬이 씁니다." }
    $row = [pscustomobject]@{ n = $n; kind = $Kind; name = $(if ($Name) { $Name } else { 'Chrome' }); dir = $full; port = $Port; color = (Get-Swatch $n).icon; flags = $(if ($Flags) { $Flags } elseif ($Kind -eq 'ai') { $AiFlags } else { '' }) }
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

if ($Paint) {
    $row = @($rows | Where-Object { [int]$_.n -eq $Paint }) | Select-Object -First 1
    if (-not $row) { throw "$Paint 번이 표에 없습니다." }
    Write-Output $(if (Paint-Row $row) { 1 } else { 0 }); exit 0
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
