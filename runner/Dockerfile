# Runner image for the self-hosted runners of factory projects (ARC runner
# scale sets in the k3s cluster, see streichnoah/k3s-cluster arc-runners/).
#
# The official image is minimal. It already has git, jq, curl, ssh, unzip,
# python3 and the Docker CLI. Added here what the factory workflows and the
# projects need:
#   - gh: almost every factory workflow calls the GitHub CLI
#   - build-essential: native Node modules (e.g. better-sqlite3) when no
#     prebuilt binary fits
#   - zip, xz-utils: archives in build scripts and tool downloads
#   - node-gyp: GitHub-hosted runners have it globally; pnpm needs it for
#     install scripts like better-sqlite3's "node-gyp rebuild" (mygarage,
#     2026-12-09: "node-gyp: not found"). It runs on the job's Node.
#   - kustomize: deploy.yml sets the image tag in the GitOps repository with
#     "kustomize edit set image" (preinstalled on GitHub-hosted runners)
# Node and pnpm come per job from setup-node and pnpm/action-setup (the
# version is the project's), as on GitHub-hosted runners.
#
# Built and pushed by .github/workflows/runner-image.yml as
# ghcr.io/streichnoah/factory-runner:<tree hash of runner/>.

ARG RUNNER_VERSION=2.338.2
ARG NODE_GYP_VERSION=13.1.0
ARG KUSTOMIZE_VERSION=5.8.3

# node-gyp is plain JavaScript: install it with npm here and copy only the
# package; at run time it uses whatever Node setup-node put on the PATH.
FROM node:24.22.3-bookworm-slim AS node-gyp
ARG NODE_GYP_VERSION
RUN npm install --global --prefix /opt/node-gyp "node-gyp@${NODE_GYP_VERSION}"

FROM ghcr.io/actions/actions-runner:${RUNNER_VERSION}
ARG KUSTOMIZE_VERSION

USER root
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends build-essential zip xz-utils ca-certificates; \
    install -d -m 755 /etc/apt/keyrings; \
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
      -o /etc/apt/keyrings/githubcli-archive-keyring.gpg; \
    chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg; \
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
      > /etc/apt/sources.list.d/github-cli.list; \
    apt-get update; \
    apt-get install -y --no-install-recommends gh; \
    rm -rf /var/lib/apt/lists/*

# kustomize from its GitHub release, checked against the release's checksums.
RUN set -eux; \
    base="https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize%2Fv${KUSTOMIZE_VERSION}"; \
    file="kustomize_v${KUSTOMIZE_VERSION}_linux_amd64.tar.gz"; \
    cd /tmp; \
    curl -fsSLO "$base/$file"; \
    curl -fsSL "$base/checksums.txt" | grep " $file\$" | sha256sum -c -; \
    tar -xzf "$file" -C /usr/local/bin kustomize; \
    rm "$file"

COPY --from=node-gyp /opt/node-gyp/lib/node_modules/node-gyp /opt/node-gyp
RUN ln -s /opt/node-gyp/bin/node-gyp.js /usr/local/bin/node-gyp

USER runner
