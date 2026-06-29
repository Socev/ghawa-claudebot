#!/usr/bin/env bash
# run.sh — draait als gebruiker 'claude'. Richt git in, houdt de repo-clone up to date,
# en start + bewaakt de Claude-API (server.js). GEEN Drive-sync (anders dan Second Brain).
#
# Verwachte env (in Olares Studio in te stellen):
#   GIT_REPO_URL   bv. https://github.com/Socev/ghawa-site.git
#   GITHUB_PAT     fine-grained PAT met contents:write op ALLEEN die repo
#   REPO_DIR       /opt/data/repo (default)
#   API_SECRET     gedeeld geheim dat n8n in elke body meestuurt
#   GIT_USER_NAME / GIT_USER_EMAIL  identiteit voor commits
set -u
export HOME=/opt/data
export PATH=/usr/local/bin:/opt/data/bin:$PATH
REPO_DIR="${REPO_DIR:-/opt/data/repo}"
REPO_URL="${GIT_REPO_URL:-https://github.com/Socev/ghawa-site.git}"
BIN=/opt/data/bin
mkdir -p "$BIN"
log(){ echo "$(date '+%F %T') $*"; }

# ── Git inrichten (persistent op het volume) ────────────────────────────────
setup_git(){
  git config --global user.name  "${GIT_USER_NAME:-GHAWA Website Bot}"
  git config --global user.email "${GIT_USER_EMAIL:-bot@ghawa.org}"
  git config --global credential.helper store
  git config --global init.defaultBranch main
  git config --global pull.rebase false
  if [ -n "${GITHUB_PAT:-}" ]; then
    # https-push zonder interactieve login
    printf "https://x-access-token:%s@github.com\n" "$GITHUB_PAT" > "$HOME/.git-credentials"
    chmod 600 "$HOME/.git-credentials"
  else
    log "LET OP: GITHUB_PAT leeg — pushen naar GitHub zal mislukken."
  fi
}

# ── Repo klonen (1e keer) of bijwerken ──────────────────────────────────────
sync_repo(){
  if [ ! -d "$REPO_DIR/.git" ]; then
    log "repo klonen → $REPO_DIR"
    git clone "$REPO_URL" "$REPO_DIR" >> "$BIN/git.log" 2>&1 || { log "clone MISLUKT (zie git.log)"; return; }
  fi
  cd "$REPO_DIR" || return
  git fetch origin >> "$BIN/git.log" 2>&1
  # productie-branch up to date houden
  git checkout main >> "$BIN/git.log" 2>&1 && git pull origin main >> "$BIN/git.log" 2>&1
  # staging-branch garanderen (bestaat op remote? checkout; anders aanmaken vanaf main)
  if git ls-remote --exit-code --heads origin staging >/dev/null 2>&1; then
    git checkout staging >> "$BIN/git.log" 2>&1 && git pull origin staging >> "$BIN/git.log" 2>&1
  else
    git checkout -B staging main >> "$BIN/git.log" 2>&1
    git push -u origin staging >> "$BIN/git.log" 2>&1 || log "kon staging-branch niet pushen (PAT?)"
  fi
  # node_modules warmhouden zodat 'npm run build' snel is
  if [ -f package.json ] && [ ! -d node_modules ]; then
    log "npm install (eenmalig, kan even duren)"
    npm install >> "$BIN/npm.log" 2>&1 || log "npm install gaf een fout (zie npm.log)"
  fi
}

start_api(){
  node /app/server.js >> "$BIN/api.log" 2>&1 &
  API_PID=$!; log "claude-api gestart (pid $API_PID)"
}

# ── setup-checks ────────────────────────────────────────────────────────────
[ -d /opt/data/.claude ] || log "LET OP: Claude nog niet ingelogd — draai 'claude' als gebruiker claude (seed-stap)."

setup_git
sync_repo
start_api

# supervisor: api altijd herstarten; repo periodiek verversen
SYNC_EVERY=300; last_sync=$(date +%s)
while true; do
  kill -0 "$API_PID" 2>/dev/null || { log "api herstart"; start_api; }
  now=$(date +%s)
  if [ $(( now - last_sync )) -ge "$SYNC_EVERY" ]; then sync_repo; last_sync=$now; fi
  sleep 30
done
