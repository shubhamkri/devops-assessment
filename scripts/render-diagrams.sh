#!/usr/bin/env bash
# Render the Mermaid blocks in docs/architecture.md to PNGs in docs/images/.
set -euo pipefail
cd "$(dirname "$0")/../docs"
names=(aws-architecture cicd-flow iam-model observability-flow)
tmp="$(mktemp -d -p .)"; trap 'rm -rf "$tmp"' EXIT
awk -v dir="$tmp" '/^```mermaid/{n++; f=sprintf("%s/%d.mmd",dir,n); next} /^```/{f=""} f{print > f}' architecture.md
for i in "${!names[@]}"; do
  docker run --rm -u "$(id -u):$(id -g)" -v "$PWD":/data minlag/mermaid-cli \
    -i "/data/$tmp/$((i+1)).mmd" -o "/data/images/${names[$i]}.png" -b white -s 2
done
