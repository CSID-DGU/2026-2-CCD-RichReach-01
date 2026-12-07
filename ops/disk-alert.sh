#!/usr/bin/env bash
# 서버 디스크 사용률이 임계값을 넘으면 알림을 보내고, 정상으로 돌아오면 복구 알림을 보낸다.
# 서버 cron으로 주기(예: 30분)마다 실행한다. 설치 방법은 ops/README.md를 본다.
#
# 설정(환경변수, 모두 선택):
#   DISK_ALERT_THRESHOLD  경고 기준 사용률(%). 기본 80
#   DISK_ALERT_PATH       확인할 경로. 기본 /
#   DISK_ALERT_STATE      마지막 알림 상태를 적는 파일. 기본 ~/.richreach-disk-alert.state
#   OPS_ENV_FILE          웹훅 주소(DEPLOY_WEBHOOK_URL)가 든 파일. 기본 ~/.richreach-ops.env
#
# 같은 상태에서는 하루에 한 번만 경고한다. (30분마다 도는 cron이 같은 알림을 반복하지 않게)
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

if [ "$usage" -ge "$threshold" ]; then
  if [ "$last" != "alert $today" ]; then
    bash "$dir/notify.sh" warning "⚠️ 서버 디스크 ${usage}% (기준 ${threshold}%)" \
"호스트: ${host}
경로: ${path} 사용률 ${usage}%
정리: docker system df 로 확인한 뒤 docker builder prune -f 를 실행하세요."
    echo "alert $today" > "$state_file"
  fi
else
  case "$last" in
    alert*)
      bash "$dir/notify.sh" success "✅ 서버 디스크 정상 (${usage}%)" \
"호스트: ${host}
경로: ${path} 사용률 ${usage}% (기준 ${threshold}% 아래로 돌아왔습니다)"
      ;;
  esac
  echo "ok" > "$state_file"
fi
exit 0
