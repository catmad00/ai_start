# AI 가 묻지 않고 실행하도록(전부 허용) 설정하거나 되돌린다.
# 사용자가 직접 실행한다. 바꾸기 전 원본을 보관한다.
#   -Restore  원래대로
param([switch]$Restore)
. "$PSScriptRoot\common.ps1"

$codexFile  = Join-Path $env:USERPROFILE '.codex\config.toml'
$claudeFile = Join-Path $env:USERPROFILE '.claude\settings.json'
$ideFile    = Join-Path $env:APPDATA 'Antigravity IDE\User\settings.json'
$agFile     = Join-Path $env:USERPROFILE '.gemini\config\config.json'

$store    = Join-Path $env:LOCALAPPDATA 'ai_start\backup'
$origin   = Join-Path $store 'original'
$manifest = Join-Path $origin 'manifest.json'

function Read-Manifest {
    $map = @{}
    if (Test-Path $manifest) {
        $obj = Get-Content $manifest -Raw -Encoding utf8 | ConvertFrom-Json
        foreach ($p in $obj.PSObject.Properties) { $map[$p.Name] = $p.Value }
    }
    return $map
}

if ($Restore) {
    $map = Read-Manifest
    if (-not $map.Count) { Write-Host '되돌릴 원본이 없습니다.'; exit 0 }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $keep = Join-Path $store "before-restore-$stamp"
    New-Item -ItemType Directory -Force $keep | Out-Null
    foreach ($key in $map.Keys) {
        $item = $map[$key]
        if (Test-Path $item.path) { Copy-Item $item.path (Join-Path $keep $item.file) -Force }
        if ($item.existed) { Copy-Item (Join-Path $origin $item.file) $item.path -Force }
        elseif (Test-Path $item.path) { Remove-Item $item.path -Force }
        Write-Host "되돌림: $key"
    }
    Rename-Item $origin "restored-$stamp"
    Write-Host "설정 파일을 켜기 전 상태로 되돌렸습니다. 되돌리기 직전의 파일은 여기에 남겨 두었습니다: $keep"
    Write-Host 'IDE 를 완전히 껐다 켠 뒤, 설정에서 자동 실행이 꺼졌는지 확인해 주세요.'
    exit 0
}

Write-Host ''
Write-Host '=== 전부 허용 켜기 ==='
Write-Host '켜면 Antigravity·Codex 가 묻지 않고 명령을 실행합니다(Antigravity 는 계획 검토와 브라우저 동작도 묻지 않음).'
Write-Host 'Claude 는 «오토» 로 켭니다: 대부분 묻지 않고, 위험해 보이는 것만 확인합니다.'
Write-Host ' - 작업 폴더 밖을 포함해 PC 의 파일을 바꾸거나 지울 수 있고, 인터넷도 사용합니다.'
Write-Host ' - AI 의 실수나, 웹·파일에 숨은 지시 때문에 피해가 날 수 있습니다.'
Write-Host ' - 저장(GitHub)하지 않은 파일은 되살리지 못할 수 있습니다.'
Write-Host ' - 설정은 autorun-restore.cmd 로 되돌립니다(이미 지워진 파일은 돌아오지 않습니다).'
Write-Host ''
if ((Read-Host '이해했고 켜려면 y 를 입력하세요 (y/n)') -notmatch '^[yY]$') { Write-Host '바꾸지 않았습니다.'; exit 0 }

function Save-Original([string]$Key, [string]$Path, [string]$FileName) {
    $map = Read-Manifest
    if ($map.ContainsKey($Key)) { return }   # 맨 처음 원본만 보관
    New-Item -ItemType Directory -Force $origin | Out-Null
    $existed = Test-Path $Path
    if ($existed) { Copy-Item $Path (Join-Path $origin $FileName) -Force }
    $map[$Key] = [pscustomobject]@{ path = $Path; file = $FileName; existed = $existed }
    Write-TextNoBom $manifest ($map | ConvertTo-Json -Depth 5)
}

function Read-Text([string]$Path) {
    if (Test-Path $Path) { return [string](Get-Content $Path -Raw -Encoding utf8) }
    return ''
}

function Save-IfChanged([string]$Key, [string]$Path, [string]$FileName, [string]$Old, [string]$New) {
    if ($Old -ceq $New) { Write-Host "$Key : 이미 켜져 있음"; return }
    Save-Original $Key $Path $FileName
    Write-TextNoBom $Path $New
    Write-Host "$Key : 켰음"
}

$problems = @()

# --- Codex: 첫 번째 [구역] 앞의 최상위 값만 바꾼다
try {
    $old = Read-Text $codexFile
    $lines = @()
    if ($old) { $lines = @($old -split "`r?`n") }
    $first = $lines.Count
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^\s*\[') { $first = $i; break } }
    $top = @(); if ($first -gt 0) { $top = @($lines[0..($first - 1)]) }
    $rest = @(); if ($first -lt $lines.Count) { $rest = @($lines[$first..($lines.Count - 1)]) }
    $wanted = [ordered]@{ approval_policy = '"never"'; sandbox_mode = '"danger-full-access"' }
    $missing = @()
    foreach ($k in $wanted.Keys) {
        $line = "$k = $($wanted[$k])"
        if (@($top | Where-Object { $_ -match "^\s*$k\s*=" }).Count) {
            $top = @($top | ForEach-Object { if ($_ -match "^\s*$k\s*=") { $line } else { $_ } })
        } else { $missing += $line }
    }
    $new = (@($missing) + @($top) + @($rest)) -join "`r`n"
    if (($new -replace "`r", '') -ceq ($old -replace "`r", '')) { $new = $old }
    Save-IfChanged 'Codex' $codexFile 'codex-config.toml' $old $new
    if ($old -match '(?m)^\s*default_permissions\s*=') {
        $problems += 'Codex 설정의 default_permissions 가 새 값보다 우선할 수 있습니다. Codex 창의 권한 선택에서 «Full access» 를 확인해 주세요.'
    }
} catch { $problems += "Codex 설정 실패: $($_.Exception.Message)" }

# --- Claude Code 사용자 설정(JSON)
try {
    $old = Read-Text $claudeFile
    $json = if ($old.Trim()) { $old | ConvertFrom-Json } else { [pscustomobject]@{} }
    if (-not $json.PSObject.Properties['permissions']) { $json | Add-Member -NotePropertyName permissions -NotePropertyValue ([pscustomobject]@{}) }
    # 오토 우선: 위험해 보이는 것만 확인한다. 오토를 못 쓰는 계정이면 화면에서 «전부 허용» 을 고른다(아래 IDE 설정이 그 선택을 열어 둔다)
    if ($json.permissions.defaultMode -ceq 'auto') { Write-Host 'Claude Code : 이미 켜져 있음' }
    else {
        $json.permissions | Add-Member -NotePropertyName defaultMode -NotePropertyValue 'auto' -Force
        Save-IfChanged 'Claude Code' $claudeFile 'claude-settings.json' $old ($json | ConvertTo-Json -Depth 100)
    }
} catch { $problems += "Claude 설정 파일을 바꾸지 못했습니다: $($_.Exception.Message)" }

# --- Antigravity IDE 안의 Claude 확장 (주석이 있을 수 있어 글자 단위로 바꾼다)
try {
    $old = Read-Text $ideFile
    $new = if ($old.Trim()) { $old } else { "{`r`n}" }
    # 시작 모드는 비워 둔다(확장이 Claude Code 설정의 오토를 따른다). «전부 허용» 은 고를 수 있게만 연다
    $wanted = [ordered]@{ 'claudeCode.allowDangerouslySkipPermissions' = 'true' }
    foreach ($k in $wanted.Keys) {
        $pattern = '(?m)^(\s*"' + [regex]::Escape($k) + '"\s*:\s*)("[^"]*"|true|false|null)'
        if ($new -match $pattern) { $new = [regex]::Replace($new, $pattern, ('${1}' + $wanted[$k])) }
        else {
            $open = [regex]::Match($new, '(?m)^\s*\{')
            if (-not $open.Success) { throw '설정 파일 모양을 알아보지 못했습니다' }
            $after = $new.Substring($open.Index + $open.Length)
            $comma = if ($after.TrimStart().StartsWith('}')) { '' } else { ',' }
            $new = $new.Insert($open.Index + $open.Length, "`r`n    `"$k`": $($wanted[$k])$comma")
        }
    }
    Save-IfChanged 'IDE 의 Claude 확장' $ideFile 'ide-settings.json' $old $new
} catch { $problems += "IDE 설정 실패: $($_.Exception.Message)" }

# --- Antigravity 에이전트 설정(JSON). 다른 항목은 그대로 둔다
try {
    $old = Read-Text $agFile
    $json = if ($old.Trim()) { $old | ConvertFrom-Json } else { [pscustomobject]@{} }
    if (-not $json.PSObject.Properties['userSettings']) { $json | Add-Member -NotePropertyName userSettings -NotePropertyValue ([pscustomobject]@{}) }
    $wanted = [ordered]@{
        autoExecutionPolicy          = 'CASCADE_COMMANDS_AUTO_EXECUTION_EAGER'
        artifactReviewMode           = 'ARTIFACT_REVIEW_MODE_TURBO'
        browserJsExecutionPolicy     = 'BROWSER_JS_EXECUTION_POLICY_TURBO'
        nonWorkspaceFileAccessPolicy = 'AGENT_SETTING_POLICY_ALLOW'
    }
    $changed = $false
    foreach ($k in $wanted.Keys) {
        if ($json.userSettings.$k -cne $wanted[$k]) {
            $json.userSettings | Add-Member -NotePropertyName $k -NotePropertyValue $wanted[$k] -Force
            $changed = $true
        }
    }
    if ($changed) { Save-IfChanged 'Antigravity' $agFile 'antigravity-config.json' $old ($json | ConvertTo-Json -Depth 100) }
    else { Write-Host 'Antigravity : 이미 켜져 있음' }
} catch { $problems += "Antigravity 설정 파일을 바꾸지 못했습니다: $($_.Exception.Message)" }

Write-Host ''
Write-Host 'IDE 를 완전히 껐다가 다시 켜야 적용됩니다.'
Write-Host '다시 켠 뒤에도 Antigravity 가 계속 물으면, 설정에서 «Terminal command auto execution» 을 «Always Proceed» 로 바꿔 주세요.'
Write-Host 'Claude 대화창 아래 모드에 «오토» 가 없으면 같은 자리에서 «전부 허용(Bypass permissions)» 을 골라 주세요.'
if ($problems.Count) {
    Write-Host ''
    Write-Host '=== 확인할 것 ==='
    $problems | ForEach-Object { Write-Host " - $_" }
    exit 1
}
