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
  git switch -q main && git pull -q --prune && git branch -qd "$branch" && echo "merged PR #$pr: $1 ($(git rev-parse --short HEAD))" || return 1
  # Argo CD's refresh annotations: read main now instead of at the next poll. Before PolicyStack
  # is installed there is nothing to refresh, so a failure here is not an error.
  oc annotate applicationsets.argoproj.io --all -n openshift-gitops argocd.argoproj.io/application-set-refresh=true --overwrite >/dev/null 2>&1
  oc annotate applications.argoproj.io --all -n openshift-gitops argocd.argoproj.io/refresh=normal --overwrite >/dev/null 2>&1
  return 0
}
