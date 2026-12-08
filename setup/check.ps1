# 점검표. 아무것도 바꾸지 않는다.
. "$PSScriptRoot\common.ps1"
Update-SessionPath

$rows = New-Object System.Collections.ArrayList
function Add-Row($Item, [bool]$Ok, $Note = '') {
    $state = if ($Ok) { '됨' } else { '안 됨' }
    [void]$rows.Add([pscustomobject]@{ '항목' = $Item; '상태' = $state; '메모' = $Note })
}

Add-Row 'Antigravity IDE' ([bool](Find-IdeCommand))
foreach ($t in 'git', 'gh', 'node', 'pnpm.cmd', 'uv', 'claude', 'codex.cmd', 'agy') { Add-Row ($t -replace '\.cmd$', '') (Test-Tool $t) }

$gh = (Test-Tool 'gh') -and (Invoke-Quiet { gh auth status --hostname github.com })
Add-Row 'GitHub 로그인' $gh

if (Test-Tool 'claude') {
    $ok = $false; $note = ''
    try {
        # 요금제 정보만 쓰고 나머지(이메일 등)는 버린다
        $s = claude auth status | Out-String | ConvertFrom-Json
        $ok = [bool]$s.loggedIn
        $note = (@($s.subscriptionType, $s.planTier) | Where-Object { $_ }) -join ' / '
    } catch {}
    Add-Row 'Claude 로그인' $ok $note
}
if (Test-Tool 'codex.cmd') { Add-Row 'Codex 로그인' (Invoke-Quiet { codex.cmd login status }) }

# AI 전용 크롬(선택) — 번호 표가 있으면 몇 개이고 몇 개가 떠 있는지
$chromeTable = Join-Path $env:LOCALAPPDATA 'ai_start\ai-chrome\profiles.json'
if (Test-Path $chromeTable) {
    $chromes = @(([System.IO.File]::ReadAllText($chromeTable) | ConvertFrom-Json) | ForEach-Object { $_ })
    $up = @($chromes | Where-Object { try { [void](Invoke-WebRequest -UseBasicParsing -TimeoutSec 1 "http://127.0.0.1:$($_.port)/json/version"); $true } catch { $false } })
    Add-Row 'AI 전용 크롬' ($chromes.Count -gt 0) "$($chromes.Count)개 · 떠 있음 $($up.Count)개"
} else { Add-Row 'AI 전용 크롬' $false '선택 — 만들려면 ai-chrome.ps1 -Count <계정 수>' }

$rows | Format-Table -AutoSize | Out-String | Write-Host
Write-Host '쓰지 않는 AI 의 «안 됨» 은 괜찮습니다. Antigravity 의 로그인과 «Always Proceed» 는 IDE 에서 직접 확인해 주세요.'
