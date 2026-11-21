# ship "<title>": the lab's stand-in for GitHub's ci check + PR + merge
ship() {
  local branch pr merged api=http://gitea.gitea.svc:3000/api/v1/repos/lab-user/fleet
  branch=$(git branch --show-current)
  [ "$branch" != main ] || { echo "ship: run it on a branch, not main"; return 1; }
  mise run validate || return 1
  git push -qu origin "$branch" || return 1
  pr=$(curl -fsS -u "lab-user:$GITEA_PASSWORD" -H 'Content-Type: application/json' \
    -d "$(jq -n --arg t "$1" --arg h "$branch" '{title: $t, head: $h, base: "main"}')" "$api/pulls" | jq .number)
  [[ $pr =~ ^[0-9]+$ ]] || { echo "ship: no pull request created"; return 1; }
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    curl -fsS -o /dev/null -u "lab-user:$GITEA_PASSWORD" -H 'Content-Type: application/json' \
      -d '{"Do": "merge", "delete_branch_after_merge": true}' "$api/pulls/$pr/merge" && { merged=1; break; }
    sleep 3
  done
  [ -n "$merged" ] || { echo "ship: PR #$pr not merged; merge it in Gitea"; return 1; }
  git switch -q main && git pull -q --prune && git branch -qd "$branch" && echo "merged PR #$pr: $1 ($(git rev-parse --short HEAD))"
}
