# 프로그램 설치. 여러 번 실행해도 안전하다(이미 있으면 건너뛴다).
#   -AI "claude,codex"  가진 AI 만 ("none" 이면 Antigravity 만)
#   -SkipPython         파이썬 도구 빼기
#   -Check              아무것도 설치하지 않고 계획만 보기
param(
    [string]$AI = 'claude,codex',
    [switch]$SkipPython,
    [switch]$Check
)
. "$PSScriptRoot\common.ps1"
Update-SessionPath

$ais = @($AI.ToLower() -split '[,\s]+' | Where-Object { $_ })
$unknown = @($ais | Where-Object { $_ -notin 'claude', 'codex', 'none' })
if ($unknown.Count) { throw "알 수 없는 AI 이름: $($unknown -join ', ') (claude, codex, none 중에서)" }

$apps = @(
    @{ Name = 'Antigravity IDE'; Id = 'Google.AntigravityIDE'; Test = { [bool](Find-IdeCommand) } }
    @{ Name = 'Git';             Id = 'Git.Git';               Test = { Test-Tool 'git' } }
    @{ Name = 'GitHub CLI';      Id = 'GitHub.cli';            Test = { Test-Tool 'gh' } }
    @{ Name = 'Node.js LTS';     Id = 'OpenJS.NodeJS.LTS';     Test = { Test-Tool 'node' } }
    @{ Name = 'Chrome';          Id = 'Google.Chrome';         Test = {
        (Test-Path "$env:ProgramFiles\Google\Chrome\Application\chrome.exe") -or
        (Test-Path "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe") -or
        (Test-Path "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe") } }
    @{ Name = 'Antigravity CLI'; Id = 'Google.AntigravityCLI'; Test = { Test-Tool 'agy' } }
)
if (-not $SkipPython) { $apps += @{ Name = 'uv (파이썬 도구)'; Id = 'astral-sh.uv'; Test = { Test-Tool 'uv' } } }
if ($ais -contains 'claude') { $apps += @{ Name = 'Claude Code'; Id = 'Anthropic.ClaudeCode'; Test = { Test-Tool 'claude' } } }

$npmTools = @( @{ Name = 'pnpm'; Package = 'pnpm'; Command = 'pnpm.cmd' } )
if ($ais -contains 'codex') { $npmTools += @{ Name = 'Codex CLI'; Package = '@openai/codex'; Command = 'codex.cmd' } }

$extensions = @()
if ($ais -contains 'claude') { $extensions += 'anthropic.claude-code' }
if ($ais -contains 'codex')  { $extensions += 'openai.chatgpt' }

Write-Host ''
Write-Host '=== 설치 목록 ==='
$apps | ForEach-Object { Write-Host " - $($_.Name)" }
$npmTools | ForEach-Object { Write-Host " - $($_.Name)" }
$extensions | ForEach-Object { Write-Host " - Antigravity IDE 확장: $_" }
Write-Host '설치 중 Windows 가 «이 앱이 디바이스를 변경하도록 허용할까요?» 를 물으면 [예] 를 눌러 주세요.'
Write-Host ''

if ($Check) {
    Write-Host '=== 지금 상태 (아무것도 설치하지 않음) ==='
    if (-not (Test-Tool 'winget')) { Write-Host ' winget: 없음 - «앱 설치 관리자» 가 필요합니다' }
    foreach ($a in $apps) { $s = if (& $a.Test) { '이미 있음' } else { '설치 예정' }; Write-Host " $($a.Name): $s" }
    foreach ($n in $npmTools) { $s = if (Test-Tool $n.Command) { '이미 있음' } else { '설치 예정' }; Write-Host " $($n.Name): $s" }
    $ide = Find-IdeCommand
    $have = if ($ide) { @(Get-IdeExtensions $ide) } else { @() }
    foreach ($e in $extensions) { $s = if ($have -contains $e) { '이미 있음' } else { '설치 예정' }; Write-Host " 확장 ${e}: $s" }
    exit 0
}

if (-not (Test-Tool 'winget')) {
    Write-Host 'winget 이 없습니다. Microsoft Store 에서 «앱 설치 관리자(App Installer)» 를 설치한 뒤 다시 실행해 주세요.'
    exit 1
}

$failed = @()
foreach ($a in $apps) {
    if (& $a.Test) { Write-Host "[건너뜀] $($a.Name) - 이미 있음"; continue }
    Write-Host "[설치] $($a.Name) ..."
    $ErrorActionPreference = 'Continue'
    winget install --id $a.Id -e --source winget --silent --accept-package-agreements --accept-source-agreements --disable-interactivity
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    Update-SessionPath
    if ($code -ne 0 -and -not (& $a.Test)) { $failed += "$($a.Name) (winget 코드 $code)" }
}

foreach ($n in $npmTools) {
    if (Test-Tool $n.Command) { Write-Host "[건너뜀] $($n.Name) - 이미 있음"; continue }
    if (-not (Test-Tool 'npm.cmd')) { $failed += "$($n.Name) (Node.js 가 아직 안 보임 - 창을 새로 열고 다시 실행)"; continue }
    Write-Host "[설치] $($n.Name) ..."
    $ErrorActionPreference = 'Continue'
    & npm.cmd install -g $n.Package
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    Update-SessionPath
    if ($code -ne 0) { $failed += "$($n.Name) (npm 코드 $code)" }
}

$ide = Find-IdeCommand
if ($extensions.Count -and -not $ide) {
    $failed += 'IDE 확장 (Antigravity IDE 를 찾지 못함)'
} elseif ($extensions.Count) {
    $have = @(Get-IdeExtensions $ide)
    foreach ($e in $extensions) {
        if ($have -contains $e) { Write-Host "[건너뜀] 확장 $e - 이미 있음"; continue }
        Write-Host "[설치] 확장 $e ..."
        if (-not (Invoke-Quiet { & $ide --install-extension $e })) { $failed += "확장 $e" }
    }
}

Write-Host ''
if ($failed.Count) {
    Write-Host '=== 안 된 것 ==='
    $failed | ForEach-Object { Write-Host " - $_" }
    Write-Host '다시 실행하면 끝난 것은 건너뜁니다.'
    exit 1
}
Write-Host '설치 완료. 다음 단계는 로그인입니다.'
