#!/bin/sh
set -eu
remote=${LAND_REMOTE:-origin}
base=${LAND_BASE:-dev}
cd "$(git rev-parse --show-toplevel)"

fail() {
  echo "$1" >&2
  exit 1
}

branch=$(git symbolic-ref --quiet --short HEAD) || fail "现在不在分支上：先 git switch -c task/<名字>。"
case "$branch" in
dev | main) fail "$branch 上不能 land：先 git switch -c task/<名字>，把这次的改动提交在任务分支上。" ;;
esac
[ -z "$(git status --porcelain --untracked-files=no)" ] || fail "还有没提交的改动：先提交，检查跑的才是要推送的内容。"

git fetch --quiet "$remote" "$base"
git merge-base --is-ancestor "$remote/$base" HEAD ||
  fail "$branch 没包含 $remote/$base 的最新提交：先 git rebase $remote/${base}，检查要跑在合并后的代码上。"
changed=$(git diff --name-only "$remote/$base" HEAD)
[ -n "$changed" ] || fail "$branch 和 $remote/$base 没有差别。"

targets=$(printf '%s\n' "$changed" | awk '
  /^services\/ai-gateway\// { print "check-gateway" }
  /^apps\/pad\// { print "ci-pad"; print "ci-generated" }
  /^apps\/board\// { print "check-board" }
  /^packages\/native_ink\// { print "ci-ink"; print "ci-pad" }
  /^packages\/classroom-protocol\// { print "check-protocol"; print "check-board"; print "ci-pad" }
  /^tools\// || /^\.githooks\// || /^Makefile$/ || /^\.gitlab-ci\.yml$/ { print "ci-tooling"; print "lint-tools" }
' | sort -u | tr '\n' ' ')

if [ -n "$targets" ]; then
  echo "按改动跑检查：$targets"
  make $targets
else
  echo "改动不涉及代码，不跑检查。"
fi

git push --set-upstream "$remote" "$branch" \
  -o merge_request.create \
  -o "merge_request.target=$base" \
  -o merge_request.remove_source_branch
