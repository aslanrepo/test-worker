#!/bin/sh
# Очередь задач воркера на issues GitHub этого репозитория.
# Задача — открытый issue владельца репозитория с заголовком "[gen] ..." без метки in-progress.
# Команды:
#   queue.sh wait                 — ждёт задачу, печатает её и выходит (запускать фоном)
#   queue.sh start <N>            — метка in-progress и комментарий «▶ в работе»
#   queue.sh answer <N> <текст>   — комментарий с ответом, issue закрывается
#   queue.sh fail <N> <причина>   — комментарий с причиной, метка failed, issue закрывается
# Текст «-» читается из stdin.
set -e
repo="${WORKER_REPO:-$(git -C "$(dirname "$0")" config --get remote.origin.url | sed -E 's#(\.git)?$##; s#.*github\.com[:/]##')}"
api() { gh api "repos/$repo/$@"; }
text() { [ "$1" = "-" ] && cat || printf '%s' "$1"; }

case "$1" in
  wait)
    while :; do
      hit=$(api "issues?state=open&per_page=50&sort=created&direction=asc" --jq '
        [.[] | select(.pull_request|not)
             | select(.author_association=="OWNER")
             | select(.title|startswith("[gen]"))
             | select([.labels[].name]|index("in-progress")|not)]
        | first | select(.)
        | "TASK #\(.number)\nTITLE: \(.title)\n---\n\(.body // "")"') || hit=""
      [ -n "$hit" ] && { printf '%s\n' "$hit"; exit 0; }
      sleep "${WORKER_POLL:-10}"
    done ;;
  start)
    api "issues/$2/labels" -f "labels[]=in-progress" >/dev/null
    api "issues/$2/comments" -f body="▶ в работе $(date -u +%H:%M) UTC" >/dev/null ;;
  answer)
    api "issues/$2/comments" -f body="$(text "$3")" >/dev/null
    api "issues/$2" -X PATCH -f state=closed -f state_reason=completed >/dev/null ;;
  fail)
    api "issues/$2/comments" -f body="✖ $(text "$3")" >/dev/null
    api "issues/$2/labels" -f "labels[]=failed" >/dev/null
    api "issues/$2" -X PATCH -f state=closed -f state_reason=not_planned >/dev/null ;;
  *) echo "usage: queue.sh wait|start N|answer N TEXT|fail N TEXT" >&2; exit 2 ;;
esac
