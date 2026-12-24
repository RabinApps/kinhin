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
        cat >/dev/null
        if [ ! -e "$KINHIN_FAKE_DOCKER/registered-$2" ]; then
            : >"$KINHIN_FAKE_DOCKER/registered-$2"
            : >"$runners/$2"
        fi
        ;;
    rm)
        # docker rm --force NAME
        name="$2"
        rm -f "${containers:?}/${name:?}"
        ;;
    *) echo "unknown command: $command" >&2; exit 1 ;;
esac
