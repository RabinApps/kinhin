#!/bin/sh
# A Docker for kinhin's end-to-end tests. A container is a file in $KINHIN_FAKE_DOCKER/containers. Running a script in one
# registers its runner, which is a file in $KINHIN_FAKE_DOCKER/runners that the test's Gitea lists.
set -eu
containers="${KINHIN_FAKE_DOCKER:?}/containers"
runners="${KINHIN_FAKE_DOCKER:?}/runners"
command="$1"
shift
case "$command" in
    info) echo "29.0.0" ;;
    ps) ls "$containers" ;;
    run)
        while [ "$1" != "--name" ]; do shift; done
        echo "$2" >"$containers/$2"
        echo "$2"
        ;;
    exec)
        # docker exec -i NAME /bin/bash -ls, with the script on standard input
        case "$1 $2" in
            # A question about the container that an image is made in.
            kinhin-prepare-tmp-*) exit 0 ;;
            "-i kinhin-prepare-tmp-"*)
                # A step of the image, which says something and can take for ever.
                cat >/dev/null
                echo "step in $2"
                if [ -e "$KINHIN_FAKE_DOCKER/hangs" ]; then exec sleep 600; fi
                exit 0
                ;;
        esac
        cat >/dev/null
        if [ ! -e "$KINHIN_FAKE_DOCKER/registered-$2" ]; then
            : >"$KINHIN_FAKE_DOCKER/registered-$2"
            : >"$runners/$2"
        fi
        ;;
    rm)
        # docker rm --force NAME
        for name in "$@"; do :; done
        rm -f "${containers:?}/${name:?}"
        ;;
    # What an image is made of, and what it becomes.
    image) echo "sha256:$(printf '%064d' 0)" ;;
    commit)
        if [ -e "$KINHIN_FAKE_DOCKER/is-full" ]; then echo "no space left on device" >&2; exit 1; fi
        ;;
    *) echo "unknown command: $command" >&2; exit 1 ;;
esac
