#!/usr/bin/env bash
# 배포·서버 알림을 Discord 웹훅으로 보낸다.
#
# 사용: bash ops/notify.sh <success|failure|warning|info> "<제목>" "<본문>" ["<링크>"]
#
# - 웹훅 주소는 환경변수 DEPLOY_WEBHOOK_URL에서 읽는다. 없으면 알림만 건너뛰고 정상 종료한다.
#   (주소는 저장소에 두지 않는다. GitHub Secrets나 서버의 ~/.richreach-ops.env에 보관한다.)
# - 알림이 실패해도 배포나 점검을 실패시키지 않는다. 경고만 남기고 항상 0으로 끝난다.
#   단, NOTIFY_STRICT=1이면 보내지 못했을 때(주소 없음·형식 오류·전송 실패) 1로 끝난다.
#   전송 성공을 확인해야 하는 호출(예: disk-alert.sh가 상태를 기록하기 전)이 쓴다.
# - NOTIFY_DRY_RUN=1이면 보내지 않고 만들어진 JSON만 출력한다. (주소 없이도 확인 가능)
# - 주소는 출력하지 않는다. curl에도 인자가 아니라 표준입력으로 넘겨서 프로세스 목록에 보이지 않게 한다.
set -u

status="${1:-info}"
title="${2:-}"
body="${3:-}"
link="${4:-}"

# 보내지 못했을 때 끝내는 방법. 기본은 0(알림 때문에 배포를 실패시키지 않음), NOTIFY_STRICT=1이면 1이다.
skip() {
  echo "notify: $1" >&2
  if [ "${NOTIFY_STRICT:-}" = "1" ]; then exit 1; fi
  exit 0
}

# 제어 문자는 빼고, JSON 문자열에 들어갈 수 있게 이스케이프한다.
# 줄바꿈(\n, 8진수 012)과 탭(\t, 011)만 남기고 CR(015, CRLF 커밋 메시지의 \r)을 포함한 나머지 제어 문자는 지운다.
json_escape() {
  local s
  s=$(printf '%s' "$1" | tr -d '\000-\010\013-\037')
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\n'/\\n}
  s=${s//$'\t'/\\t}
  printf '%s' "$s"
}

case "$status" in
  success) color=3066993 ;;   # 초록
  failure) color=15158332 ;;  # 빨강
  warning) color=15105570 ;;  # 주황
  *) color=3447003 ;;         # 파랑
esac

# Discord 제한: 제목 256자, 본문 4096자
title=${title:0:250}
body=${body:0:1800}

embed="\"title\":\"$(json_escape "$title")\",\"description\":\"$(json_escape "$body")\",\"color\":${color}"
case "$link" in
  http://*|https://*) embed="${embed},\"url\":\"$(json_escape "$link")\"" ;;
esac
# allowed_mentions를 비워서 커밋 제목 등에 @everyone, @here가 있어도 아무도 호출하지 않는다.
payload="{\"embeds\":[{${embed}}],\"allowed_mentions\":{\"parse\":[]}}"

if [ "${NOTIFY_DRY_RUN:-}" = "1" ]; then
  printf '%s\n' "$payload"
  exit 0
fi

url="${DEPLOY_WEBHOOK_URL:-}"
if [ -z "$url" ]; then
  skip "DEPLOY_WEBHOOK_URL이 없어 알림을 건너뜁니다."
fi
case "$url" in
  https://*) ;;
  *) skip "웹훅 주소 형식이 올바르지 않아 알림을 건너뜁니다." ;;
esac

code=$(printf 'url = "%s"\n' "$url" | curl -sS -o /dev/null -w '%{http_code}' --max-time 10 \
  -H 'Content-Type: application/json' -d "$payload" -K - 2>/dev/null) || code=000
case "$code" in
  2??) ;;
  *) skip "알림 전송에 실패했습니다. (HTTP ${code})" ;;
esac
exit 0
