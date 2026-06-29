# ghawa-claudebot — headless Claude Code CLI als interne Olares-API,
# voor het automatisch bijwerken van de GHAWA-website (git push -> Cloudflare Pages).
# Afgeleid van de Second Brain-pod, MAAR: geen rclone/Drive-sync; wel git.
FROM node:20-bookworm-slim

# git is essentieel (node:slim bevat 'm niet standaard). gosu = privilege drop.
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl unzip bash procps tzdata gosu git \
 && rm -rf /var/lib/apt/lists/*

# Claude Code CLI (levert 'claude')
RUN npm install -g @anthropic-ai/claude-code

# Non-root gebruiker: 'claude' weigert --permission-mode bypassPermissions als root.
# node:20 heeft al uid 1000 (= node), dus kies 1001.
# HOME = /opt/data (hierop mount Olares het persistent volume).
RUN id claude 2>/dev/null || useradd -u 1001 -d /opt/data -s /bin/bash claude

ENV HOME=/opt/data
ENV REPO_DIR=/opt/data/repo
ENV GIT_REPO_URL=https://github.com/Socev/ghawa-site.git
ENV PORT=8080
ENV TZ=Europe/Amsterdam

WORKDIR /app
COPY server.js /app/server.js
COPY run.sh /app/run.sh
COPY entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/run.sh /app/entrypoint.sh

EXPOSE 8080
# entrypoint draait als root (chown volume), zakt dan naar 'claude'
ENTRYPOINT ["/app/entrypoint.sh"]
