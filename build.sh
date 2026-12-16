#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
case "${1:-}" in
    "") ;;
    --validate) ;;
    -h|--help)
        echo "Usage: ./build.sh [--validate]"
        echo "Edit config/build.pkrvars.hcl for artifact paths and vSphere settings."
        echo "For a build, set vcenter_password in the same file."
        exit 0
        ;;
    *)
        echo "Usage: ./build.sh [--validate]" >&2
        exit 2
        ;;
esac
if (( $# > 1 )); then
    echo "Usage: ./build.sh [--validate]" >&2
    exit 2
fi

config=config/build.pkrvars.hcl
if [[ ! -f "$config" ]]; then
    echo "Copy config/build.pkrvars.hcl.example to $config and edit it." >&2
    exit 1
fi
vars=("-var-file=$config")
if [[ ${1:-} == --validate ]]; then
    vars+=(-var=vcenter_password=validation-only)
fi

umask 077
mkdir -p .build
if [[ ! -f .build/packer ]]; then
    ssh-keygen -q -t ed25519 -N '' -f .build/packer
fi

packer init packer
packer validate "${vars[@]}" packer
if [[ ${1:-} != --validate ]]; then
    packer build "${vars[@]}" packer
fi
