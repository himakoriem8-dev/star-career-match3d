#!/bin/bash
# Run INSIDE the Codespace AFTER a successful editor+Android build.
# Packages the built engine (InstalledBuild-style, trimmed) into a PRIVATE
# GHCR image so future Android builds run free on GitHub Actions without
# burning Codespaces quota again. Never make the package public (UE EULA:
# engine redistribution). Requires: docker available in codespace, and
# GHCR_TOKEN env with write:packages (classic PAT) OR `gh auth` with
# write:packages scope. Aborts on any preflight failure.
set -eu
UE="${UE:-$HOME/UE59}"
IMAGE="${IMAGE:-ghcr.io/himakoriem8-dev/ue59-android:latest}"
echo "== preflight =="
[ -d "$UE/Engine/Binaries/Linux" ] || { echo "FAIL: editor not built"; exit 1; }
[ -d "$UE/Engine/Binaries/Android" ] || ls "$UE/Engine/Intermediate/Build/Android" >/dev/null 2>&1 || { echo "FAIL: no Android build outputs"; exit 1; }
command -v docker >/dev/null || { echo "FAIL: docker not available in this codespace"; exit 1; }
AVAIL_GB=$(df -BG / | tail -1 | awk '{gsub("G","",$4); print $4}')
[ "$AVAIL_GB" -ge 40 ] || { echo "FAIL: need >=40GB free to assemble image, got ${AVAIL_GB}GB"; exit 1; }
echo "preflight OK avail=${AVAIL_GB}GB image=$IMAGE"

# Trim what Actions builds never need (keeps image pullable on 114GB runner)
rm -rf "$UE/Templates" "$UE/Samples" "$UE/FeaturePacks" \
       "$UE/Engine/Intermediate/Build/Linux" \
       "$UE/Engine/DerivedDataCache" 2>/dev/null || true
du -sh "$UE"

cat > /tmp/Dockerfile.ue <<'EOF'
FROM ubuntu:24.04
RUN apt-get update -qq && apt-get install -y -qq \
  build-essential git curl unzip zip python3 ca-certificates \
  libasound2 libatk1.0-0 libcairo2 libfontconfig1 libfreetype6 libgbm1 \
  libgl1 libgtk-3-0 libnss3 libpango-1.0-0 libpulse0 libudev1 libvulkan1 \
  libx11-6 libxcomposite1 libxcursor1 libxdamage1 libxext6 libxfixes3 \
  libxi6 libxkbcommon0 libxrandr2 libxrender1 libxss1 libxtst6 xdg-user-dirs \
  && rm -rf /var/lib/apt/lists/*
COPY UE59 /opt/UE59
ENV UE_ROOT=/opt/UE59
WORKDIR /workspace
EOF
mkdir -p /tmp/ue-image && ln -sfn "$UE" /tmp/ue-image/UE59
cp /tmp/Dockerfile.ue /tmp/ue-image/Dockerfile
docker build -t "$IMAGE" /tmp/ue-image
docker images "$IMAGE"

if [ -n "${GHCR_TOKEN:-}" ]; then
  echo "$GHCR_TOKEN" | docker login ghcr.io -u himakoriem8-dev --password-stdin
else
  gh auth token | docker login ghcr.io -u himakoriem8-dev --password-stdin
fi
docker push "$IMAGE"
echo "PUSHED $IMAGE — verify package visibility is PRIVATE in GitHub Packages settings before any Actions run."
