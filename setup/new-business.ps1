# 지금 연 폴더를 «내 사업» 작업 폴더로 만든다. 저장소는 비공개만. 이미 있는 파일은 덮어쓰지 않는다.
#   -Folder <폴더>      작업 폴더(사용자가 IDE 에서 연 폴더)
#   -Name <이름>        저장소 이름(생략하면 폴더 이름, 영문이 아니면 my-business)
#   -Url <주소>         이미 있는 내 저장소
#   -LocalOnly          GitHub 없이 PC 에만
param(
    [Parameter(Mandatory = $true)][string]$Folder,
    [string]$Name,
    [string]$Url,
    [switch]$LocalOnly
)
. "$PSScriptRoot\common.ps1"
Update-SessionPath

if (-not (Test-Tool 'git')) { throw 'Git 이 없습니다. 설치를 먼저 끝내 주세요.' }
if (-not (Test-Path $Folder -PathType Container)) { throw "폴더가 없습니다: $Folder" }
$target = (Resolve-Path $Folder).Path.TrimEnd('\')
$template = (Resolve-Path (Join-Path $PSScriptRoot '..\template')).Path

# 작업 폴더로 쓰면 안 되는 곳
$blocked = @($env:USERPROFILE, [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments'), "$env:USERPROFILE\Downloads") |
    Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') }
$systemDirs = @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }
if (($target -match '^[A-Za-z]:$') -or ($blocked -contains $target) -or
    @($systemDirs | Where-Object { "$target\".StartsWith("$_\", [StringComparison]::OrdinalIgnoreCase) }).Count -or
    ($target -match '\\OneDrive[^\\]*(\\|$)')) {
    throw "이 폴더는 작업 폴더로 쓸 수 없습니다: $target`n예: C:\my-business 처럼 새 빈 폴더를 만들어 열어 주세요."
}

function Get-RepoName([string]$Address) { (($Address.TrimEnd('/') -split '[/:]')[-1]) -replace '\.git$', '' }

$hasGit = Test-Path (Join-Path $target '.git')
$originUrl = $null
if ($hasGit) { $originUrl = git -C $target config --get remote.origin.url }

if ($Url) { $Name = Get-RepoName $Url }
elseif (-not $Name) {
    if ($originUrl) { $Name = Get-RepoName $originUrl }
    else {
        $leaf = Split-Path $target -Leaf
        $Name = if ($leaf -match '^[A-Za-z0-9._-]+$' -and $leaf -notmatch '^\.+$') { $leaf } else { 'my-business' }
    }
}
if ($Name -notmatch '^[A-Za-z0-9._-]+$' -or $Name -match '^\.+$') { throw '저장소 이름은 영문·숫자·-·_ 만 써 주세요.' }

# --- 이 폴더를 써도 되는지 확인 (아무것도 바꾸기 전에)
if ($hasGit) {
    if ($originUrl -and (Get-RepoName $originUrl) -ne $Name) { throw "이 폴더는 다른 저장소와 연결되어 있습니다: $target" }
    if (-not $originUrl -and (Invoke-Quiet { git -C $target rev-parse --verify HEAD }) -and -not (Test-Path (Join-Path $target 'AGENTS.md'))) {
        throw "이 폴더에는 다른 작업 기록이 있습니다. 새 빈 폴더를 열어 주세요: $target"
    }
} else {
    if (Invoke-Quiet { git -C $target rev-parse --show-toplevel }) { throw "이 폴더는 다른 저장소 안에 있습니다: $target" }
    # IDE 가 스스로 만드는 것은 있어도 괜찮다
    $others = @(Get-ChildItem $target -Force | Where-Object { $_.Name -notin '.vscode', '.antigravity', '.antigravity-ide', '.idea', 'desktop.ini' })
    if ($others.Count) { throw "폴더가 비어 있지 않습니다. 다른 파일이 GitHub 에 섞이지 않게 새 빈 폴더를 열어 주세요: $target" }
}

$remote = $null
if (-not $LocalOnly) {
    if (-not (Invoke-Quiet { gh auth status --hostname github.com })) { throw 'GitHub 로그인이 필요합니다. login.cmd 를 먼저 실행해 주세요.' }
    $ref = if ($Url) { $Url } else { $Name }
    if (Invoke-Quiet { gh repo view $ref --json visibility }) {
        $remote = gh repo view $ref --json visibility,isEmpty,url,nameWithOwner,defaultBranchRef | ConvertFrom-Json
        if ($remote.visibility -ne 'PRIVATE') { throw '비공개 저장소가 아닙니다. 사업 정보가 담기므로 비공개 저장소를 사용해 주세요.' }
        # 이름만 같은 다른 저장소에 파일을 넣지 않는다
        if (-not $Url -and -not $originUrl -and -not $remote.isEmpty -and
            -not (Invoke-Quiet { gh api "repos/$($remote.nameWithOwner)/contents/AGENTS.md" })) {
            throw "GitHub 에 같은 이름의 다른 저장소 «$Name» 이 있습니다. 폴더 이름을 바꾸거나, 그 저장소를 쓰려면 주소를 알려 주세요."
        }
    } elseif ($Url) {
        throw '그 저장소를 찾지 못했습니다. 주소와 로그인한 계정을 확인해 주세요.'
    }
}

# --- 폴더 준비
if (-not $hasGit) { Invoke-Native { git -C $target init --quiet } }
if ($remote -and -not (git -C $target config --get remote.origin.url)) {
    Invoke-Native { git -C $target remote add origin "$($remote.url).git" }
}
if (-not (Invoke-Quiet { git -C $target rev-parse --verify HEAD })) {
    if ($remote -and -not $remote.isEmpty) {
        # 기존 저장소의 내용을 이 폴더로 가져온다
        $branch = $remote.defaultBranchRef.name
        Invoke-Native { git -C $target fetch --quiet origin }
        Invoke-Native { git -C $target checkout --quiet -B $branch "origin/$branch" }
    } else {
        Invoke-Native { git -C $target symbolic-ref HEAD refs/heads/main }
    }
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
    # 방금 넣은 틀 파일만 저장한다 (다른 파일은 건드리지 않음)
    foreach ($f in $added) { Invoke-Native { git -C $target add -- $f } }
    Invoke-Native { git -C $target commit --quiet -m 'AI 작업 틀 추가' -- $added }
}

# Claude 가 있으면 기본 플러그인을 «이 폴더에서만» 켠다(PC 전체가 아님 · 실패해도 계속)
#   ponytail: 코드를 짧게 써서 토큰 절약 · document-skills: 엑셀·워드·PPT·PDF
if (Test-Tool 'claude') {
    $plugins = @(
        @{ Market = 'DietrichGebert/ponytail'; Id = 'ponytail@ponytail' }
        @{ Market = 'anthropics/skills';       Id = 'document-skills@anthropic-agent-skills' }
    )
    Push-Location $target
    try {
        foreach ($p in $plugins) {
            if ((Invoke-Quiet { claude plugin marketplace add $p.Market --scope project }) -and
                (Invoke-Quiet { claude plugin install $p.Id --scope project })) { Write-Host "Claude 플러그인: $($p.Id)" }
            else { Write-Host "Claude 플러그인 설치 실패(나중에 다시 실행하면 됩니다): $($p.Id)" }
        }
    } finally { Pop-Location }
    $settings = '.claude/settings.json'
    if ((Test-Path (Join-Path $target $settings)) -and (git -C $target status --porcelain -- $settings)) {
        Invoke-Native { git -C $target add -- $settings }
        Invoke-Native { git -C $target commit --quiet -m 'Claude 플러그인 설정' -- $settings }
    }
}

if (-not $LocalOnly) {
    if (-not $remote) {
        Invoke-Native { gh repo create $Name --private --source $target --remote origin --push }
    } else {
        # 올리지 못한 저장이 있으면 올린다 (이미 같으면 아무 일도 없다)
        Invoke-Native { git -C $target push --quiet -u origin HEAD }
    }
}

Write-Host ''
Write-Host "작업 폴더: $target"
if (-not $LocalOnly) { Write-Host "비공개 저장소: $Name" }
Write-Host '준비 완료. 폴더를 다시 열 필요는 없습니다.'
