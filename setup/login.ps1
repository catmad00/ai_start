# 로그인 모음. 사용자가 직접 실행한다(login.cmd 더블클릭). 비밀번호는 각 회사의 화면에만 입력한다.
. "$PSScriptRoot\common.ps1"
Update-SessionPath

function Confirm-Yes([string]$Question) { (Read-Host "$Question (y/n)") -match '^[yY]' }

Write-Host '=== 1/3 GitHub (작업을 저장하는 곳) ==='
if (-not (Test-Tool 'gh') -or -not (Test-Tool 'git')) { Write-Host '먼저 설치를 끝내 주세요.'; exit 1 }

if (Invoke-Quiet { gh auth status --hostname github.com }) {
    Write-Host '이미 로그인되어 있습니다.'
} else {
    if (-not (Confirm-Yes 'GitHub 계정이 있나요?')) {
        Start-Process 'https://github.com/signup'
        Read-Host '가입 화면을 열었습니다. 가입과 이메일 인증을 마친 뒤 Enter' | Out-Null
    }
    Write-Host '화면에 나오는 코드를 브라우저에 입력해 승인해 주세요.'
    $ErrorActionPreference = 'Continue'
    gh auth login --hostname github.com --git-protocol https --web
    $ErrorActionPreference = 'Stop'
}

if (Invoke-Quiet { gh auth status --hostname github.com }) {
    Invoke-Native { gh auth setup-git --hostname github.com }
    $me = gh api user | ConvertFrom-Json
    if (-not (git config --global user.name)) {
        $name = if ($me.name) { $me.name } else { $me.login }
        git config --global user.name $name
    }
    if (-not (git config --global user.email)) {
        # 실제 이메일 대신 GitHub 의 비공개용 주소를 쓴다
        git config --global user.email "$($me.id)+$($me.login)@users.noreply.github.com"
    }
    Write-Host 'GitHub 준비 완료.'
} else {
    Write-Host 'GitHub 로그인이 끝나지 않았습니다. 이 파일을 다시 실행하면 이어집니다.'
}

$ErrorActionPreference = 'Continue'

Write-Host ''
Write-Host '=== 2/3 Claude (구독이 있을 때만) ==='
if (-not (Test-Tool 'claude')) { Write-Host '설치되어 있지 않아 건너뜁니다.' }
else {
    $loggedIn = $false
    try { $loggedIn = [bool]((claude auth status | Out-String | ConvertFrom-Json).loggedIn) } catch {}
    if ($loggedIn) { Write-Host '이미 로그인되어 있습니다.' }
    else { claude auth login }
}

Write-Host ''
Write-Host '=== 3/3 Codex (ChatGPT 계정이 있을 때만) ==='
if (-not (Test-Tool 'codex.cmd')) { Write-Host '설치되어 있지 않아 건너뜁니다.' }
elseif (Invoke-Quiet { codex.cmd login status }) { Write-Host '이미 로그인되어 있습니다.' }
else { codex.cmd login }

Write-Host ''
Write-Host '로그인 단계 끝. Antigravity IDE 의 Claude·Codex 창에서 로그인을 다시 물으면 같은 계정으로 로그인해 주세요.'

# 마지막: 전부 허용을 켤지 이 창에서 한 번 묻는다 (y 를 눌러야만 켜진다)
& "$PSScriptRoot\autorun.ps1"

Write-Host ''
Write-Host '이 창은 닫아도 됩니다. AI 대화창에 «끝났어» 라고 알려 주세요.'
