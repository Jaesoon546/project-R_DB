# WSL → SSH → RStudio Server 작업 가이드

## 팀원 빠른 시작

1. 집이나 학원의 **로컬 WSL**에서 본인 키와 서버 계정으로 [SSH 터널을 열고](#rstudio-브라우저용-터널-열기), Windows 브라우저에서 `http://localhost:8787`을 연다. 본인 서버 Linux 계정으로 로그인한다.
2. 서버에서 개인 작업 사본 `~/work/project-R_DB`를 확인한다. 사본이 있으면 서버 SSH 셸에서 `git -C ~/work/project-R_DB pull --ff-only`를 실행한다. 첫 클론은 서버에서 `mkdir -p ~/work` 실행 후 `git clone https://github.com/Jaesoon546/project-R_DB.git ~/work/project-R_DB`로 진행한다.
3. 서버에서 [개인 DB 설정](#2-개인-db-설정)을 마치고 RStudio 세션을 재시작한다. 패키지가 없으면 RStudio 콘솔에서 `source("install_packages.R")`를 실행한다.
4. [최신 분석본 조회 예제](ready_workflow.md#rstudio-팀원-조회)를 RStudio 콘솔에서 실행한다. DB 담당은 이 전에 [네 테이블 최초 적재·검증](ready_workflow.md#서버에서-적재하고-rstudio에서-읽기)을 확인한다. 팀원 한 명은 BRFSS 조회 결과를 [회의록](meeting_minutes.md)에 기록한다.

## 작업 위치 정리

**WSL에서 GCP 서버에 접속하고, 서버의 개인 폴더에서 GitHub 저장소를 클론합니다.** 브라우저에서 여는 RStudio의 R 세션은 GCP `project-diabetes`에서 실행됩니다. 서버의 R은 같은 서버의 MySQL에 `127.0.0.1:3306`으로 연결합니다.

| 작업 | 장소 | 입력 → 결과 |
|---|---|---|
| 터널 열기 | 내 PC의 WSL | SSH → Windows 브라우저에서 서버 RStudio 접속 |
| 전처리 재현 | 서버의 내 작업 사본 | 원본 CSV 3개 → `data/processed/ready/` 분석본 4개 |
| DB 데이터 분석 | 서버의 RStudio | MySQL 테이블 조회 → R 데이터프레임 |
| 공용 DB 적재 | 서버의 SSH 셸, DB 담당 계정 | 검증한 분석본 CSV → 공용 MySQL 테이블 |

## 1. 로컬 WSL에서 서버에 접속

먼저 **내 PC의 WSL**에서 기존에 성공한 일반 SSH 명령을 사용합니다. 서버 주소와 계정은 본인 접속 정보로 바꿉니다. 아래 개인키 파일명은 예시입니다. 본인 PC에서 접속에 성공한 실제 파일명을 사용합니다. 다른 PC나 팀원은 자신의 개인키 파일 경로를 지정합니다.

```bash
SERVER='리눅스계정@서버주소'
SERVER_KEY="$HOME/.ssh/id_ed25519_academy"
ls -l -- "$SERVER_KEY"
ssh -i "$SERVER_KEY" -o IdentitiesOnly=yes "$SERVER"
```

- `Identity file … not accessible: No such file or directory`가 먼저 나오면 **내 PC 쪽 경로**부터 확인합니다. WSL에서 `printf '%s\n' "$HOME"`과 `ls -lb ~/.ssh`로 홈과 파일명을 확인합니다. 현재 폴더가 `/mnt/c/…`여도 `$HOME`은 WSL 계정의 홈입니다. 이름이 비슷한 `id_ed25519_academy`와 `id_25519_academy`는 서로 다른 파일명입니다.
- 키가 Windows에 저장되어 있다면 기존에 접속했던 Windows OpenSSH/PowerShell 환경에서 실제 Windows 경로를 지정합니다. WSL에서 키를 찾지 못했다는 메시지만으로 서버에 새 키 등록이 필요하다고 판단하지 않습니다.
- 키 파일이 읽히는데도 `Permission denied (publickey)`가 발생하면 접속한 서버 주소·Linux 계정과, 그 계정에 승인된 공개키에 대응하는 개인키인지 확인합니다.
- 처음 보는 호스트 키 확인 프롬프트는 서버 관리자가 알려준 지문과 대조한 뒤 승인합니다. 기존에 접속되던 주소에서 호스트 키 변경 경고가 뜨면 관리자가 변경 여부를 확인할 때까지 중단합니다.

로그인에 성공하면 이후 저장소 작업은 **서버 SSH 셸**에서 합니다. 예를 들어 프롬프트에 `jaesun@project-diabetes`가 표시됩니다.

### RStudio 브라우저용 터널 열기

서버 셸은 저장소 작업용으로 두고, **별도의 로컬 WSL 터미널**에서 다음을 실행합니다. 변수는 터미널마다 다시 설정합니다.

```bash
SERVER='리눅스계정@서버주소'
SERVER_KEY="$HOME/.ssh/id_ed25519_academy"
ssh -i "$SERVER_KEY" -o IdentitiesOnly=yes -NT -o ExitOnForwardFailure=yes \
  -L 127.0.0.1:8787:127.0.0.1:8787 "$SERVER"
```

터미널을 열어 둔 채 Windows 브라우저에서 <http://localhost:8787>을 열고 서버의 본인 Linux 계정으로 로그인합니다. 로컬 8787이 사용 중이면 `-L 127.0.0.1:8788:127.0.0.1:8787`로 바꾸고 <http://localhost:8788>을 엽니다. 포워딩의 마지막 포트는 서버의 RStudio 포트입니다.

### GCP 서버에서 SSH 방식으로 GitHub 저장소 클론

**서버 SSH 셸**에서 먼저 기존 클론 여부를 확인합니다.

```bash
git -C "$HOME/work/project-R_DB" status --short --branch
```

브랜치가 표시되면 그 작업 사본을 사용하고 [팀원 빠른 시작](#팀원-빠른-시작)으로 이동합니다. 새 클론이 필요하면 서버가 GitHub에서 어떤 SSH 키로 인증되는지 먼저 확인합니다.

```bash
ssh -T git@github.com
git ls-remote git@github.com:Jaesoon546/project-R_DB.git HEAD
```

| 서버에서 확인한 결과 | 조치 |
|---|---|
| `git ls-remote`가 커밋 해시와 `HEAD`를 출력 | 서버에서 `mkdir -p ~/work && cd ~/work` 후 `git clone git@github.com:Jaesoon546/project-R_DB.git` 실행 |
| `Hi Jaesoon546/project-framework!` 이후 `Repository not found` | GitHub에 인증됐지만 `project-framework` 전용 키를 사용 중. 아래 절차에서 `project-R_DB`용 키 선택 |
| `Hi 다른계정!` 이후 `Repository not found` | GitHub가 해당 계정의 키를 선택함. `project-R_DB` 읽기 권한이 있는 키로 다시 확인 |
| `Permission denied (publickey)` | GitHub가 서버에서 보낸 키를 받지 않음. 키 파일 경로와 GitHub 등록 여부 확인 |
| 목적지 폴더가 이미 있고 `git status`가 실패 | 폴더 내용을 확인하고, 사본을 보존하려면 빈 새 경로로 클론한 뒤 RStudio의 작업 경로도 그에 맞춤 |
| 서버에서 `git archive … \| ssh project-diabetes` 후 공개키 오류 | 서버가 자기 자신에게 다시 SSH한 상황. 서버에 클론한 사본에서 `git status`와 `ls data/raw`로 확인 후 진행 |

`ssh -T`에서 인증 성공 메시지 뒤 `GitHub does not provide shell access`가 표시되는 것은 정상입니다. 저장소 읽기 권한은 `git ls-remote`로 판단합니다. 자세한 오류 해석은 [GitHub 클론 문제 해결](https://docs.github.com/en/repositories/creating-and-managing-repositories/troubleshooting-cloning-errors)과 [SSH 키가 연결된 계정·저장소 확인](https://docs.github.com/en/authentication/troubleshooting-ssh/error-key-already-in-use)을 참고합니다.

#### 다른 저장소용 Deploy Key가 선택되는 경우

서버에 이미 `project-R_DB` 전용 키가 있으면 그 경로를 사용합니다. 전용 키가 없으면 **서버 SSH 셸**에서 만들고, `.pub` 내용만 [project-R_DB Deploy keys](https://github.com/Jaesoon546/project-R_DB/settings/keys)에 읽기 전용으로 등록합니다. 같은 이름으로 키가 이미 있는 경우 기존 파일을 덮어쓰지 않습니다.

```bash
ssh-keygen -t ed25519 -f "$HOME/.ssh/project_r_db_ed25519" -C "project-diabetes-project-R_DB"
cat "$HOME/.ssh/project_r_db_ed25519.pub"
```

등록 후 **서버 SSH 셸**에서 그 키로 저장소 접근을 검증합니다.

```bash
repo_url='git@github.com:Jaesoon546/project-R_DB.git'
repo_ssh="ssh -F /dev/null -o IdentitiesOnly=yes -i $HOME/.ssh/project_r_db_ed25519"
git -c "core.sshCommand=$repo_ssh" ls-remote "$repo_url" HEAD
```

해시와 `HEAD`가 나오면 같은 터미널에서 클론합니다. `-c`로 지정한 키 설정은 이 작업 사본의 이후 `git pull`에도 사용됩니다.

```bash
mkdir -p "$HOME/work"
git clone -c "core.sshCommand=$repo_ssh" "$repo_url" "$HOME/work/project-R_DB"
```

마지막으로 작업 사본에서 상태와 원본을 확인합니다.

```bash
cd "$HOME/work/project-R_DB"
git status --short --branch
ls -lh data/raw
```

## 2. 개인 DB 설정

서버의 **개인** `~/.Renviron`에 아래 키를 설정한다. 기존 설정이 있으면 보존하고 값만 채운다. 비밀번호는 저장소나 채팅에 적지 않는다.

```bash
cp ~/work/project-R_DB/.Renviron.example ~/.Renviron   # 처음 한 번만. 이미 있으면 직접 편집
chmod 600 ~/.Renviron
```

```dotenv
DB_HOST=127.0.0.1
DB_PORT=3306
DB_NAME=diabetes_db
DB_USER=발급받은_조회계정
DB_PASSWORD=발급받은_비밀번호
```

RStudio 세션을 다시 시작한 뒤 연결을 확인한다.

```r
setwd("~/work/project-R_DB")
source("config/db_connect.R")
brfss <- read_ready("brfss_ready")
dim(brfss)   # 249049 24
```

기존 18열 병합본의 전처리·조회·교체는 [legacy 가이드](../legacy/README.md)에 있다.

## 연결 확인

| 상황 | 확인할 곳 |
|---|---|
| 브라우저에서 페이지가 열리지 않음 | WSL 터널이 살아 있는지 확인. 서버 SSH 셸에서 `curl -I http://127.0.0.1:8787`로 RStudio 서비스 응답 확인 |
| `Access denied` | RStudio를 재시작했는지, MySQL 계정의 해당 DB 접속·조회 권한이 있는지 확인 |
| `Table … doesn't exist` 또는 0행 | 접속 DB명 확인 후 적재 담당자가 테이블 및 적재 상태 확인 |
| 조회 시 새 열을 찾을 수 없음 | 기존 테이블 버전인지 확인하고 적재 담당자에게 전달 |
