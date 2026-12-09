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
# Node and pnpm come per job from setup-node and pnpm/action-setup (the
# version is the project's), as on GitHub-hosted runners.
#
# Built and pushed by .github/workflows/runner-image.yml as
# ghcr.io/streichnoah/factory-runner:<tree hash of runner/>.

ARG RUNNER_VERSION=2.338.2
FROM ghcr.io/actions/actions-runner:${RUNNER_VERSION}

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

USER runner
