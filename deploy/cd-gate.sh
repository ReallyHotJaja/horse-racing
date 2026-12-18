#!/usr/bin/env bash
# Решает, можно ли выкатывать релиз. Пишет ok/tag/sha/ref.
# Неуспешный CI на main не роняет gate-задачу: ok=false, выпуск не начинается.
set -euo pipefail

emit() {
  printf '%s\n' "$1"
  if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    printf '%s\n' "$1" >>"$GITHUB_OUTPUT"
  fi
}

EVENT_NAME="${EVENT_NAME:-}"
REF="${REF:-}"
CONFIRM="${CONFIRM:-}"
IMAGE_TAG_INPUT="${IMAGE_TAG_INPUT:-}"
CI_CONCLUSION="${CI_CONCLUSION:-}"
CI_BRANCH="${CI_BRANCH:-}"
CI_SHA="${CI_SHA:-}"

valid_tag() {
  local tag="$1"
  [[ "$tag" =~ ^[A-Za-z0-9_.-]{1,128}$ ]] || return 1
  [[ "$tag" != "latest" ]] || return 1
  [[ "$tag" == .* || "$tag" == -* ]] && return 1
  return 0
}

if [[ "$EVENT_NAME" == "workflow_dispatch" ]]; then
  if [[ "$REF" != "refs/heads/main" ]]; then
    echo "Manual deployment is allowed only from main."
    exit 1
  fi

  if [[ "$CONFIRM" != "deploy" ]]; then
    echo "Type deploy to confirm."
    exit 1
  fi

  if ! valid_tag "$IMAGE_TAG_INPUT"; then
    echo "Invalid image tag."
    exit 1
  fi

  emit "ok=true"
  emit "tag=${IMAGE_TAG_INPUT}"
  emit "sha="
  emit "ref=${GITHUB_SHA:-}"
  exit 0
fi

if [[ "$CI_CONCLUSION" != "success" || "$CI_BRANCH" != "main" ]]; then
  echo "CI did not succeed on main."
  emit "ok=false"
  emit "tag="
  emit "sha="
  emit "ref="
  exit 0
fi

if ! valid_tag "$CI_SHA"; then
  echo "CI SHA is not a valid image tag."
  exit 1
fi

emit "ok=true"
emit "tag=${CI_SHA}"
emit "sha=${CI_SHA}"
emit "ref=${CI_SHA}"
