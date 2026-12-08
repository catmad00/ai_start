# 설치 안내 (설치를 맡은 AI 용)

사용자는 비개발자다. **쉬운 한국어**로, 한 번에 한 단계씩 안내한다. 명령은 네가 실행하고, 결과를 짧게 설명한다.

## 지킬 것

- 로그인과 «전부 허용» 은 **새 창을 띄워 주기만** 한다. 입력은 사용자가 그 창에서 직접 한다. 네 터미널에서 대신 실행하거나, 입력을 넣어 주거나, 창을 조작하지 않는다.
- 권한 설정 파일을 네가 직접 고치지 않는다.
- 비밀번호·인증 코드·키를 묻거나 대화에 받지 않는다. 로그인 파일을 열지 않는다.
- 지우기·결제 전에는 반드시 묻는다.
- 실패하면 성공했다고 말하지 않는다. 오류를 보여 주고 원인을 확인한 뒤 같은 단계를 다시 한다. 스크립트는 다시 실행해도 된다.

## 진행표 — 처음과 단계가 끝날 때마다 보여 준다

| 순서 | 할 일 | 누가 | 끝났는지 확인 |
|---|---|---|---|
| 1 | Google 계정 · Antigravity IDE 설치 · 로그인 | 사용자 | 이 대화를 하고 있으면 끝 |
| 2 | 프로그램 설치 | AI (허용 창은 사용자) | `check.ps1` |
| 3 | GitHub 가입·이메일 인증·로그인 | 사용자 (AI 가 띄운 창) | `check.ps1` 의 «GitHub 로그인» |
| 4 | Claude·ChatGPT 로그인 (구독·계정이 있는 것만) | 사용자 (AI 가 띄운 창) | `check.ps1` |
| 5 | 연 폴더를 내 작업 폴더로 만들기 | AI | 폴더에 `AGENTS.md` 와 비공개 저장소가 있음 |
| 6 | 묻지 않고 실행 켜기 (선택) | 사용자 (로그인 창 마지막에 y) | 사용자에게 확인 |
| 7 | AI 전용 크롬 만들기 (선택, 구글 계정 수만큼) | AI (확장 2개 넣기·로그인은 사용자) | `check.ps1` 의 «AI 전용 크롬» |
| 8 | 시작 인터뷰 | 사용자·AI | 이 대화에서 이어 감 |

- 각 줄에 ✅ 끝남 / ▶ 지금 / ⬜ 남음 / ➖ 건너뜀 을 표시하고, **지금 할 일 하나만** 설명한다.
- «했어요» 라는 말을 들으면 확인할 수 있는 것은 점검해서 확인한다.
- 다시 요청받았으면(이어서 하기) 키트를 받은 뒤 `check.ps1` 부터 실행해 끝난 줄을 표시하고 남은 곳부터 한다.
- 계정이 없으면 가입 → 이메일 인증 → 로그인 순서로 안내한다. 가입 정보는 대화에 받지 않는다.

## 0. 확인

Windows 인지 확인한다. Windows 가 아니면 «아직 Windows 만 지원합니다» 라고 알리고 멈춘다.

지금 사용자가 **연 폴더의 전체 경로**를 확인해 둔다(`<연 폴더>`). **이 폴더가 그대로 내 작업 폴더가 된다.** 사용자가 폴더를 다시 열 필요가 없다.

- 키트 파일은 `<연 폴더>` 에 풀거나 복사하지 않는다.
- 설치 전에 폴더를 확인한다. 비어 있어야 한다(`.vscode` 처럼 IDE 가 만든 것은 괜찮다). 이미 이 키트로 만든 작업 폴더면 이어서 한다.
- 폴더가 없거나, 다른 파일이 있거나, OneDrive·바탕 화면·문서·다운로드·사용자 폴더·드라이브 맨 위(`C:\`)면 **설치를 시작하기 전에** «`C:\my-business` 같은 새 빈 폴더를 만들어 열고 다시 말해 주세요» 라고 안내한다.
- 네 임시 파일도 이 폴더에 만들지 않는다.

## 1. 키트 받기

Git 이 없어도 되게 압축 파일로 받는다. `<소유자>/<저장소>` 는 **사용자가 준 주소**에서 가져온다(다른 주소로 바꾸지 않는다).

```powershell
$repo = '<소유자>/<저장소>'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$release = Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest" -Headers @{ 'User-Agent' = 'ai-start' }
$dest = Join-Path $env:LOCALAPPDATA ('ai_start\kit\' + ($release.tag_name -replace '[^A-Za-z0-9._-]', '_'))
if (-not (Test-Path $dest)) {
    $zip = Join-Path $env:TEMP ("ai_start-" + [guid]::NewGuid().ToString('N') + '.zip')
    Invoke-WebRequest $release.zipball_url -OutFile $zip -UseBasicParsing -Headers @{ 'User-Agent' = 'ai-start' }
    Expand-Archive $zip -DestinationPath $dest
}
$kit = (Get-ChildItem $dest -Directory | Select-Object -First 1).FullName
$kit
```

정식 배포판(release)이 없어서 실패하면 그렇게 알리고 멈춘다. 다른 갈래를 대신 받지 않는다.
받은 뒤 `$kit` 안의 `setup` 스크립트를 읽고, 설치 계획을 확인한다: `powershell -NoProfile -ExecutionPolicy Bypass -File "$kit\setup\install.ps1" -Check`

## 2. 한 번만 묻기

아래를 **한 메시지로** 알리고 답을 하나만 받는다. 그 뒤 단계는 다시 허락을 묻지 않고 이어 간다.

1. 설치 목록 — `install.ps1 -Check` 결과를 쉬운 말로(Claude 가 있으면 작업 폴더에만 Claude 플러그인 2개: 토큰 절약 · 엑셀·문서). Windows 허용 창은 [예] 를 눌러 달라고 한다.
2. «설치 뒤 로그인 창이 뜹니다. 지금 폴더가 작업 폴더가 되고, GitHub 에는 비공개 저장소 `<저장소 이름>` 으로 만듭니다(이 키트로 만든 것이 이미 있으면 가져옵니다).» — `<저장소 이름>` 은 폴더 이름, 영문·숫자가 아니면 `my-business`.
3. 질문: «Antigravity 말고 쓰는 AI 구독이 있나요? Claude / ChatGPT(Codex) / 둘 다 / 없음·모름 — 답하면 바로 시작합니다.»

사용자가 처음부터 기존 저장소 주소를 알려 주었으면 6단계에서 `-Url` 로 쓴다(따로 묻지 않는다).

## 3. 설치

`-AI` 는 `claude,codex` / `claude` / `codex` / `none`.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$kit\setup\install.ps1" -AI "<답>"
```

- 몇 분 이상 걸릴 수 있다. 시간 제한을 길게 두거나 끝날 때까지 기다린다.
- 성공하면 **바로 4단계로** 간다.

## 4. 로그인 (창은 AI 가, 입력은 사용자가)

로그인 창을 띄운다.

```powershell
Start-Process -FilePath "$kit\login.cmd"
```

창을 띄우기 전에 README 의 «꼭 알아 두세요» 에 있는 «묻지 않고 실행» 의 위험을 두 줄로 알린다. 그다음 «새로 뜬 검은 창에서 로그인해 주세요. 마지막에 «묻지 않고 실행» 을 켤지 물으면 원할 때만 y 를 누르세요. 끝나면 알려 주세요» 라고 말한다. 창이 안 뜨면 `explorer "$kit"` 로 폴더를 열고 `login.cmd` 를 더블클릭하게 한다.

## 5. 점검

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$kit\setup\check.ps1"
```

사용자가 쓰는 AI 의 항목만 «됨» 이면 된다. 방금 설치한 프로그램이 «안 됨» 이면 IDE 를 껐다 켠 뒤 다시 점검한다.

## 6. 내 작업 폴더

점검에서 GitHub 가 «됨» 이면 바로 실행한다.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$kit\setup\new-business.ps1" -Folder "<연 폴더>"
# 기존 저장소가 있으면
powershell -NoProfile -ExecutionPolicy Bypass -File "$kit\setup\new-business.ps1" -Folder "<연 폴더>" -Url "<주소>"
```

폴더나 저장소 이름 때문에 멈추면 그 이유를 알리고, 파일을 옮기거나 지워서 해결하지 않는다.

## 7. 묻지 않고 실행 확인

4단계 로그인 창의 마지막에서 사용자가 이미 선택한다. 여기서는 켰는지 묻기만 한다.

- 건너뛰었는데 나중에 원하면 `autorun-on.cmd` 창을 띄운다(`Start-Process`). 동의 입력은 사용자가 그 창에서 한다. 실행이 거부되면 우회하지 말고 사용자가 더블클릭하게 한다.
- 켠 뒤 IDE 를 다시 켰는데도 Antigravity 가 계속 물으면 설정의 «Always Proceed» 를 화면을 보며 안내한다.
- Claude 는 «오토» 로 켠다. Claude 대화창 아래 모드가 «오토» 가 아니거나 오토를 고를 수 없으면(계정·요금제에 따라 없음) 같은 자리에서 «전부 허용(Bypass permissions)» 을 고르도록 화면을 보며 안내한다.

## 7-1. AI 전용 크롬 (선택)

AI 가 웹을 대신 보고 누를 때 쓰는 크롬이다. **구글 계정 하나에 크롬 하나**, 번호와 색으로 구별한다. 평소 쓰는 크롬은 건드리지 않는다.

1. «AI 가 쓸 구글 계정이 몇 개인가요? (모르면 1)» 하고 숫자만 묻는다. 이메일·비밀번호는 묻지 않는다.
2. 실행한다. 크롬이 작업표시줄에 번호 단추로 **최소화되어** 뜬다(지금 창을 가리지 않는다). 다시 실행해도 중복으로 만들지 않는다.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$kit\setup\ai-chrome.ps1" -Count <숫자>
```

3. 끝에 나온 «사람이 할 일» 을 크롬마다 쉬운 말로 안내한다(작업표시줄의 번호 단추를 눌러 그 크롬을 연다):
   - 주소창에 `chrome://extensions` → 오른쪽 위 «개발자 모드» 켜기 → [압축해제된 확장 프로그램 로드]로 안내에 나온 **두 폴더**(색·번호)를 하나씩 고른다 → 퍼즐 단추에서 번호 확장을 핀으로 고정.
   - 그다음 그 크롬에서 구글 로그인. «동기화 사용» 이 나오면 **[설정]** 으로 들어가 «확장 프로그램»·«테마» 동기화를 끈다 — 켜 두면 평소 크롬 색까지 바뀐다.
4. 나중에 계정이 늘면 `-Add`, 목록은 `-List`, 꺼진 크롬 다시 켜기는 `-Start <번호>`.

## 8. 마무리 — 같은 대화에서 바로 시작

폴더를 다시 열거나 새 대화를 열라고 하지 않는다.

1. `<연 폴더>\AGENTS.md` 를 **지금 읽고**, 이제부터 그 규칙을 따른다(이 설치 안내의 «지킬 것» 도 계속 지킨다).
2. 된 것과 안 된 것을 짧은 표로 알려 준다.
3. «준비가 끝났어요. 바로 사업 이야기를 시작할까요?» 라고 묻고, 좋다고 하면 `<연 폴더>\.agents\skills\start\SKILL.md` 를 읽고 따른다.
4. 한 줄 덧붙인다: «전부 허용을 켰다면 편할 때 IDE 를 한 번 껐다 켜세요. 같은 폴더가 다시 열립니다. 다음부터는 이 폴더를 열고 말하면 됩니다.»
