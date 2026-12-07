#!/usr/bin/env bash
# 서버 디스크 사용률이 임계값을 넘으면(초과) 알림을 보내고, 정상(임계값 이하)으로 돌아오면 복구 알림을 보낸다.
# 서버 cron으로 주기(예: 30분)마다 실행한다. 설치 방법은 ops/README.md를 본다.
#
# 설정(환경변수, 모두 선택):
#   DISK_ALERT_THRESHOLD  경고 기준 사용률(%). 사용률이 이 값을 넘으면(초과) 경고한다. 기본 80
#   DISK_ALERT_PATH       확인할 경로. 기본 /
#   DISK_ALERT_STATE      마지막 알림 상태를 적는 파일. 기본 ~/.richreach-disk-alert.state
#   OPS_ENV_FILE          웹훅 주소(DEPLOY_WEBHOOK_URL)가 든 파일. 기본 ~/.richreach-ops.env
#
# - 같은 상태에서는 하루에 한 번만 경고한다. (30분마다 도는 cron이 같은 알림을 반복하지 않게)
# - 상태는 알림이 실제로 전송된 뒤에만 기록한다. 전송에 실패하면 기록하지 않아 다음 실행에서 다시 시도한다.
# - NOTIFY_DRY_RUN=1(미리보기)이면 알림을 보내지 않으므로 상태도 기록하지 않는다.
set -u

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
env_file="${OPS_ENV_FILE:-$HOME/.richreach-ops.env}"
if [ -f "$env_file" ]; then
  set -a
  # shellcheck disable=SC1090
  . "$env_file"
  set +a
fi

threshold="${DISK_ALERT_THRESHOLD:-80}"
path="${DISK_ALERT_PATH:-/}"
state_file="${DISK_ALERT_STATE:-$HOME/.richreach-disk-alert.state}"

usage=$(df --output=pcent "$path" 2>/dev/null | tail -n 1 | tr -dc '0-9')
if [ -z "$usage" ]; then
  echo "disk-alert: 사용률을 읽지 못했습니다. (경로: $path)" >&2
  exit 1
fi

host=$(hostname)
today=$(date +%F)
last=""
[ -f "$state_file" ] && last=$(cat "$state_file" 2>/dev/null)

# 상태를 기록한다. 미리보기(dry-run)는 아무것도 보내지 않았으므로 기록하지 않는다.
record() {
  [ "${NOTIFY_DRY_RUN:-}" = "1" ] || echo "$1" > "$state_file"
}

# 전송 성공을 종료 코드로 확인해야 해서 NOTIFY_STRICT=1로 호출한다.
send() {
  NOTIFY_STRICT=1 bash "$dir/notify.sh" "$@"
}

if [ "$usage" -gt "$threshold" ]; then
  if [ "$last" != "alert $today" ]; then
    if send warning "⚠️ 서버 디스크 ${usage}% (기준 ${threshold}% 초과)" \
"호스트: ${host}
경로: ${path} 사용률 ${usage}%
정리: docker system df 로 확인한 뒤 docker builder prune -f 를 실행하세요."; then
      record "alert $today"
    fi
  fi
else
  case "$last" in
    alert*)
      # 복구 알림이 전송된 뒤에만 정상으로 기록한다. 실패하면 경고 상태를 유지해 다음 실행에서 다시 시도한다.
      if send success "✅ 서버 디스크 정상 (${usage}%)" \
"호스트: ${host}
경로: ${path} 사용률 ${usage}% (기준 ${threshold}% 이하로 돌아왔습니다)"; then
        record "ok"
      fi
      ;;
    *)
      record "ok"
      ;;
  esac
fi
exit 0
