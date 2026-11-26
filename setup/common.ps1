# 여러 설치 스크립트가 함께 쓰는 기능
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

function Update-SessionPath {
    $parts = @(
        $env:Path,
        [Environment]::GetEnvironmentVariable('Path', 'Machine'),
        [Environment]::GetEnvironmentVariable('Path', 'User'),
        "$env:APPDATA\npm"
    ) -join ';'
    $env:Path = (($parts -split ';' | Where-Object { $_ } | Select-Object -Unique) -join ';')
}

function Test-Tool([string]$Name) {
    [bool](Get-Command $Name -ErrorAction SilentlyContinue)
}

function Find-IdeCommand {
    $candidates = @(
        "$env:LOCALAPPDATA\Programs\Antigravity IDE\bin\antigravity-ide.cmd",
        "$env:ProgramFiles\Antigravity IDE\bin\antigravity-ide.cmd"
    )
    foreach ($c in $candidates) { if (Test-Path $c) { return $c } }
    $cmd = Get-Command 'antigravity-ide' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

# 바깥 프로그램을 실행하고 성공 여부만 돌려준다 (오류 출력 때문에 스크립트가 멈추지 않게)
function Invoke-Quiet([scriptblock]$Block) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & $Block *> $null; return ($LASTEXITCODE -eq 0) }
    catch { return $false }
    finally { $ErrorActionPreference = $old }
}

# 바깥 프로그램을 실행하고, 실패하면 멈춘다
function Invoke-Native([scriptblock]$Block) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $Block
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    if ($code -ne 0) { throw "명령이 실패했습니다(코드 $code): $Block" }
}

# IDE 는 목록을 보여 줄 때 경고를 함께 내보내기도 해서, 경고 때문에 멈추지 않게 한다
function Get-IdeExtensions([string]$Ide) {
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { return @(& $Ide --list-extensions 2>$null | ForEach-Object { "$_".Trim() }) }
    finally { $ErrorActionPreference = $old }
}

function Write-TextNoBom([string]$Path, [string]$Text) {
    $dir = Split-Path $Path -Parent
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
}
