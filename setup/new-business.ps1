# «내 사업» 작업 폴더를 만든다. 저장소는 비공개만. 이미 있는 파일은 덮어쓰지 않는다.
#   -Name my-business   저장소 이름(영문)
#   -Url <주소>         이미 있는 내 저장소
#   -Root <폴더>        만들 위치
#   -LocalOnly          GitHub 없이 PC 에만
param(
    [string]$Name = 'my-business',
    [string]$Url,
    [string]$Root = (Join-Path $env:USERPROFILE 'ai-work'),
    [switch]$LocalOnly
)
. "$PSScriptRoot\common.ps1"
Update-SessionPath

if ($Url) { $Name = (($Url.TrimEnd('/') -split '[/:]')[-1]) -replace '\.git$', '' }
if ($Name -notmatch '^[A-Za-z0-9._-]+$' -or $Name -match '^\.+$') { throw '저장소 이름은 영문·숫자·-·_ 만 써 주세요.' }
$target = Join-Path $Root $Name
$template = (Resolve-Path (Join-Path $PSScriptRoot '..\template')).Path

if (-not (Test-Tool 'git')) { throw 'Git 이 없습니다. 설치를 먼저 끝내 주세요.' }

$ref = if ($Url) { $Url } else { $Name }
$remoteExists = $false
if (-not $LocalOnly) {
    if (-not (Invoke-Quiet { gh auth status --hostname github.com })) { throw 'GitHub 로그인이 필요합니다. login.cmd 를 먼저 실행해 주세요.' }
    $remoteExists = Invoke-Quiet { gh repo view $ref --json visibility }
    if ($Url -and -not $remoteExists) { throw '그 저장소를 찾지 못했습니다. 주소와 로그인한 계정을 확인해 주세요.' }
    if ($remoteExists) {
        $visibility = (gh repo view $ref --json visibility | ConvertFrom-Json).visibility
        if ($visibility -ne 'PRIVATE') { throw '비공개 저장소가 아닙니다. 사업 정보가 담기므로 비공개 저장소를 사용해 주세요.' }
    }
}

if (Test-Path (Join-Path $target '.git')) {
    # 같은 이름의 다른 폴더에 섞어 넣지 않도록 연결 대상을 확인한다
    if (-not $LocalOnly -and $remoteExists) {
        $originUrl = git -C $target config --get remote.origin.url
        if (-not $originUrl -or (($originUrl.TrimEnd('/') -replace '\.git$', '') -split '[/:]')[-1] -ne $Name) {
            throw "이미 있는 폴더가 이 저장소와 연결되어 있지 않습니다: $target"
        }
    }
} else {
    if ((Test-Path $target) -and @(Get-ChildItem $target -Force).Count) { throw "폴더가 비어 있지 않습니다: $target" }
    if ($remoteExists) {
        New-Item -ItemType Directory -Force $Root | Out-Null
        Invoke-Native { gh repo clone $ref $target }
    } else {
        New-Item -ItemType Directory -Force $target | Out-Null
        Invoke-Native { git -C $target init --quiet }
    }
}
if (-not (Invoke-Quiet { git -C $target rev-parse --verify HEAD })) {
    Invoke-Native { git -C $target symbolic-ref HEAD refs/heads/main }
}

# 틀에서 «없는 파일만» 복사
$added = @()
Get-ChildItem $template -Recurse -File -Force | ForEach-Object {
    $rel = $_.FullName.Substring($template.Length + 1)
    $dest = Join-Path $target $rel
    if (-not (Test-Path $dest)) {
        New-Item -ItemType Directory -Force (Split-Path $dest -Parent) | Out-Null
        Copy-Item $_.FullName $dest
        $added += ($rel -replace '\\', '/')
    }
}

if ($added.Count) {
    # 방금 넣은 틀 파일만 저장한다 (사용자의 다른 파일은 건드리지 않음)
    foreach ($f in $added) { Invoke-Native { git -C $target add -- $f } }
    Invoke-Native { git -C $target commit --quiet -m 'AI 작업 틀 추가' -- $added }
}

if (-not $LocalOnly) {
    if (-not $remoteExists) {
        Invoke-Native { gh repo create $Name --private --source $target --remote origin --push }
    } elseif ($added.Count) {
        Invoke-Native { git -C $target push -u origin HEAD }
    }
}

Write-Host ''
Write-Host "작업 폴더: $target"
$ide = Find-IdeCommand
if ($ide -and -not $LocalOnly) { & $ide $target }
Write-Host 'Antigravity IDE 에서 이 폴더를 연 상태로, 새 대화에 «시작» 이라고 입력하세요.'
