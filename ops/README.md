# ops: 배포 알림과 서버 모니터링

dev 서버(EC2)의 배포 결과와 디스크 상태를 Discord 채널로 알린다. 이슈 #474.

| 파일 | 하는 일 | 누가 쓰나 |
|---|---|---|
| `notify.sh` | Discord 웹훅으로 알림을 보내는 공용 스크립트 | 배포 워크플로, `disk-alert.sh` |
| `disk-alert.sh` | 디스크 사용률이 기준을 넘으면 경고, 정상으로 돌아오면 복구 알림 | 서버 cron |
| `../.github/workflows/deploy-dev.yml` | 배포가 끝나면 결과 알림 | GitHub Actions |

## 웹훅 주소(비밀)

주소를 아는 사람은 누구나 그 채널에 메시지를 보낼 수 있다. **저장소, 이슈, PR, 채팅, 스크린샷에 붙여 넣지 않는다.**
실수로 노출했으면 Discord에서 해당 웹후크를 삭제하고 새로 만들면 이전 주소는 쓸 수 없다.

주소는 쓰는 곳마다 따로 보관한다. 이름은 모두 `DEPLOY_WEBHOOK_URL`이다.

| 쓰는 곳 | 보관 위치 |
|---|---|
| 배포 워크플로 | GitHub 저장소 Settings → Secrets and variables → Actions → `DEPLOY_WEBHOOK_URL` |
| 서버 디스크 알람 | 서버의 `~/.richreach-ops.env` (권한 600, 저장소에 없음) |

웹훅 주소가 없으면 알림만 건너뛰고 배포나 점검은 정상으로 진행된다.

### Discord에서 웹훅 만들기

1. 알림 전용 채널을 만든다. (예: `#배포-알림`) 규칙·공지 채널에 섞지 않는다.
2. 채널 편집 → 연동 → 웹후크 → 새 웹후크. 채널을 알림 채널로 지정하고 이름을 정한다.
3. 웹후크 URL 복사. 서버 관리 권한이 필요하다.

## 배포 알림 (GitHub Actions)

`deploy-dev.yml`의 마지막 `Notify` 단계가 항상 실행되어 성공, 실패, 취소를 알린다.
메시지에는 브랜치, 커밋 해시와 제목 첫 줄, 실행한 사람, 실행 로그 링크가 들어간다. 서버 주소나 비밀은 넣지 않는다.
`@everyone` 같은 멘션이 커밋 제목에 있어도 아무도 호출하지 않는다.

### 시험

1. 성공 알림: 이 변경을 develop에 머지하면 자동 배포가 돌고, 끝나면 성공 알림이 온다.
2. 실패 알림: Actions 탭 → Deploy Dev → Run workflow에서 `force_fail`을 켜고 실행한다.
   배포 단계 **이전에** 일부러 실패하므로 서버(실행 중인 컨테이너, 백업 폴더)는 바뀌지 않는다. 실패 알림이 온다.
3. 확인: 시험 뒤 서버에서 `docker ps`가 그대로 `healthy`이고 `~/richreach-before-*` 폴더가 늘지 않았는지 본다.

## 디스크 알람 (서버 cron)

### 설치 (서버에서 한 번)

```bash
# 1) 웹훅 주소 파일 (권한 600). 주소를 따옴표 안에 직접 입력한다. 셸 기록에 남지 않게 편집기로 만드는 것을 권장한다.
nano ~/.richreach-ops.env
#   DEPLOY_WEBHOOK_URL="https://discord.com/api/webhooks/..."
chmod 600 ~/.richreach-ops.env

# 2) cron 등록 (30분마다)
crontab -e
#   */30 * * * * bash $HOME/richreach/ops/disk-alert.sh >/dev/null 2>&1
```

- 배포가 `~/richreach` 폴더를 통째로 교체하므로, 교체되는 순간 몇 초 동안은 cron이 실패할 수 있다. 다음 주기에 정상으로 돌아오니 무시해도 된다.
- 기준은 기본 80%이고, 사용률이 기준을 **넘으면(초과)** 경고한다. (80%는 정상, 81%부터 경고) 바꾸려면 cron 줄 앞에 `DISK_ALERT_THRESHOLD=70`처럼 붙인다.
- 같은 상태에서는 하루에 한 번만 경고한다. 기준 이하로 내려오면 복구 알림을 한 번 보낸다.
- 알림이 **실제로 전송된 뒤에만** 상태를 기록한다. 웹훅이 잠깐 실패해도 다음 실행(30분 뒤)에 다시 시도한다.

### 시험

```bash
# 보내지 않고 메시지만 확인 (웹훅 없이도 가능). 미리보기는 상태를 기록하지 않는다.
NOTIFY_DRY_RUN=1 DISK_ALERT_THRESHOLD=1 DISK_ALERT_STATE=/tmp/disk-test.state bash ~/richreach/ops/disk-alert.sh

# 실제로 보내서 채널에 오는지 확인: 기준을 1%로 낮춰 실행하고, 이어서 100%로 바꿔 복구 알림도 확인
rm -f /tmp/disk-test.state
DISK_ALERT_THRESHOLD=1 DISK_ALERT_STATE=/tmp/disk-test.state bash ~/richreach/ops/disk-alert.sh
DISK_ALERT_THRESHOLD=100 DISK_ALERT_STATE=/tmp/disk-test.state bash ~/richreach/ops/disk-alert.sh
rm -f /tmp/disk-test.state
```

시험 상태 파일(`/tmp/disk-test.state`)을 따로 쓰므로 실제 알람 상태에는 영향이 없다.

### 경고가 오면

```bash
docker system df          # Images, Build Cache의 RECLAIMABLE 확인
docker builder prune -f   # 사용하지 않는 빌드 캐시 정리
```

## AWS 기본 알람 (콘솔에서 직접 설정, 코드 없음)

CloudWatch → 경보 → 경보 생성에서 아래를 만든다. 알림은 SNS 주제를 만들어 이메일로 받는다.
(SNS에서 Discord로 바로 보내는 기능은 없어서, Discord 연동은 이번 범위가 아니다.)

| 대상 | 지표 | 제안 기준 |
|---|---|---|
| EC2 | `StatusCheckFailed` | 1 이상이 2번 연속 |
| RDS | `FreeStorageSpace` | 2GB 이하 |
| RDS | `DatabaseConnections` | 사용 중인 최대 연결의 80% 이상 |

디스크 사용률과 메모리는 CloudWatch 에이전트가 있어야 볼 수 있어서 디스크는 위 `disk-alert.sh`로 대신한다.

## 문제 해결

| 증상 | 확인 |
|---|---|
| 알림이 안 온다 | Secret 이름이 정확히 `DEPLOY_WEBHOOK_URL`인지, 주소 끝이 잘리지 않았는지. 워크플로 로그의 Notify 단계에 "알림을 건너뜁니다"가 있으면 주소가 비어 있는 것 |
| "HTTP 4xx" 경고 | 웹훅이 삭제되었거나 주소가 틀림. Discord에서 새로 만들어 Secret을 다시 등록 |
| "HTTP 429" | Discord 전송 제한. 잠시 후 정상. 디스크 알람은 전송이 성공할 때까지 다음 실행에서 다시 시도한다 |
| cron 알림이 안 온다 | `bash ~/richreach/ops/disk-alert.sh`를 직접 실행해 오류를 본다. `~/.richreach-ops.env` 파일과 권한을 확인 |
