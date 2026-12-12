#!/bin/bash
#
# Build the MGI p2go-homology GAF with gopreprocess. Runs as root inside
# the container started by the Jenkinsfile.
#
# Nothing from the Jenkins workspace is mounted writable: everything is
# written to /out inside the container and the Jenkinsfile copies it out
# with `docker cp`, so no root-owned file can land in the workspace.
#
# Environment:
#   TARGET_GO_PREPROCESS_BRANCH  branch of geneontology/gopreprocess to run
#
# Output, under /out:
#   mgi-p2go-homology.gaf.gz    the product
#   intermediate/*.gaf.gz       the per-stage GAFs merged into it
#   inputs/*.gz                 the human and rat source files this run read
#   logs/<make target>.log.gz   full output of each gopreprocess stage
#   gopreprocess-commit.txt     the gopreprocess commit that was run
set -euo pipefail

: "${TARGET_GO_PREPROCESS_BRANCH:?}"

OUT=/out
mkdir -p "$OUT/logs" "$OUT/intermediate" "$OUT/inputs"

compress_logs() { gzip -f "$OUT"/logs/*.log 2>/dev/null || true; }
trap compress_logs EXIT

# WARNING: MEGAHACK -- the Jenkins host's docker network DNS is broken.
echo 'nameserver 8.8.8.8' > /etc/resolv.conf
echo 'search lbl.gov' >> /etc/resolv.conf

# pystow, which gopreprocess downloads with, keeps its files in $HOME/.data.
export HOME=/root
DATA="$HOME/.data"

mkdir -p /work
cd /work
git clone --depth 1 -b "$TARGET_GO_PREPROCESS_BRANCH" https://github.com/geneontology/gopreprocess.git
cd gopreprocess
git rev-parse HEAD > "$OUT/gopreprocess-commit.txt"
echo "gopreprocess $TARGET_GO_PREPROCESS_BRANCH at $(cat "$OUT/gopreprocess-commit.txt")"

poetry install

for target in download_human download_rat convert_rat convert_human convert_p2g_annotations merge_gafs; do
    echo "[$(date -u +%FT%TZ)] make $target"
    if ! make "$target" > "$OUT/logs/$target.log" 2>&1; then
        echo "make $target failed; last lines of its log:"
        tail -n 60 "$OUT/logs/$target.log"
        exit 1
    fi
done

cp "$DATA/GAF_OUTPUT/mgi-p2go-homology.gaf.gz" "$OUT/"
for f in "$DATA"/GAF_OUTPUT/*.gaf; do
    gzip -c "$f" > "$OUT/intermediate/$(basename "$f").gz"
done
for d in HUMAN HUMAN_ISO RGD; do
    for f in "$DATA/$d"/*; do
        gzip -c "$f" > "$OUT/inputs/$d-$(basename "$f").gz"
    done
done

ls -l "$OUT" "$OUT/intermediate" "$OUT/inputs"
