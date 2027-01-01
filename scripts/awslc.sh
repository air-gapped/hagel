#!/bin/sh
# Makes AWS-LC for musl in dist/awslc-musl, for programs that fetch over HTTPS: scripts/awslc.sh
# Blood's makers publish the library for glibc only. This runs their own recipe, unchanged, in Alpine, whose C library is musl.
# Needs Podman and the internet, once. The recipe pins the commit of AWS-LC and checks the names and a small program.
# Alpine's packages come from its 3.23 branch and are not pinned.
set -eu
cd "$(dirname "$0")/.."
out=dist/awslc-musl
[ ! -e "$out" ] || { echo "awslc.sh: $out is there already; remove it to make it again" >&2; exit 1; }
mkdir -p dist
new=$(mktemp -d dist/awslc.XXXXXXXX)
trap 'rm -rf "$new" "$new.id"' EXIT
podman build --layers=false --iidfile "$new.id" --build-arg "JOBS=${JOBS:-4}" --output "type=local,dest=$new" -f - scripts <<'END'
FROM docker.io/library/alpine:3.23.8@sha256:469c9ea410b9215eaee7976ba6c0639039b444be8e5d638f7abbada189971eb2 AS build
RUN apk add --no-cache build-base cmake samurai go perl python3 git linux-headers
WORKDIR /r
# v5.19.0-1, the version that tls.awslc in package.lock names
RUN git init -q . && \
    for seconds_to_wait in 5 15 45 0; do \
        ! git fetch -q --depth 1 https://github.com/anomalyco/awslc.git 9574f96ae7013fd1a25f23340703655fb36c97d2 || break; \
        sleep "$seconds_to_wait"; \
    done && \
    git checkout -q FETCH_HEAD
ARG JOBS
RUN CMAKE_BUILD_PARALLEL_LEVEL=$JOBS GOFLAGS=-mod=mod python3 scripts/build.py --target linux-x64
RUN mv .build/linux-x64/stage/awslc-5.19.0-1-linux-x64 /out
FROM scratch
COPY --from=build /out /
END
[ -f "$new/lib/libanomaly_awslc_ssl.a" ] || { echo "awslc.sh: the recipe gave no library" >&2; exit 1; }
chmod 755 "$new"
mv "$new" "$out"
podman rmi "$(cat "$new.id")" >/dev/null # Podman keeps an image too.
echo "$out"
