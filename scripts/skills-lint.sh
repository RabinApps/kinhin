#!/bin/bash
# Skills lint: SKILL.md frontmatter, plus command drift against the CLI.
#
# `skills/` is shipped product surface — the agent skills for *using* kinhin —
# so a renamed or removed command must fail here instead of a skill lying to
# the agent that trusts it. Two check families over skills/*/SKILL.md:
#
#   1. Frontmatter: the file starts with a `---` block carrying `name:` equal
#      to the skill's directory and a non-empty `description:` (that line is
#      what an agent's skill matcher reads to decide when to load it).
#   2. Command drift: every backticked `kinhin <command>` must name a command
#      the CLI declares (CommandCatalog.swift, aliases included) and, when it
#      has a plain second word, a subcommand it declares or the help screen
#      documents (scripts/golden/cli-help.txt, kept equal to `kinhin help` by
#      a test). A word after `help` is exempt: `help <topic>` is accepted.
#
# Grep/sed/awk only — no toolchain, bash 3.2 compatible. Runs in CI's docs job
# (ubuntu) and locally via scripts/check.sh.
set -euo pipefail

cd "$(dirname "$0")/.."

catalog_src="Sources/kinhin/Commands/Spec/CommandCatalog.swift"
help_src="scripts/golden/cli-help.txt"

skills=(skills/*/SKILL.md)
if [[ ! -e ${skills[0]} ]]; then
    echo "skills lint: no skills found (skills/*/SKILL.md)" >&2
    exit 1
fi

# MARK: - Command vocabulary (from the command catalog + the help screen)

# The catalog declares each command as `name: "x"` (and `aliases: ["y"]`) at a
# fixed indentation: 12 spaces for a top-level command, 20 for a subcommand (16 and 24 once the
# table sits inside all(on:)).
# Heads are the top-level names and aliases; pairs are `<top> <sub>`.
catalog_words=$(awk '
    /^ +(name|aliases): / {
        # Counted here, not with ` {12}`: some mawk builds panic on a regex interval.
        match($0, /^ +/)
        level = RLENGTH
        # 12/20 in the flat table; 16/24 once the table moved into all(on:).
        if (level != 12 && level != 16 && level != 20 && level != 24) next
        key = ($0 ~ /^ +name:/) ? "name" : "aliases"
        line = $0
        n = 0
        while (match(line, /"[a-z][a-z0-9 -]*"/)) {
            tokens[++n] = substr(line, RSTART + 1, RLENGTH - 2)
            line = substr(line, RSTART + RLENGTH)
        }
        for (i = 1; i <= n; i++) {
            if (level == 12 || level == 16) {
                if (key == "name") top = tokens[i]
                print "H " tokens[i]
            } else {
                print "P " top " " tokens[i]
            }
        }
    }' "$catalog_src" || true)

# The help screen rows: `    config init   Write a starter config file`. The USAGE rows start with `kinhin`.
help_rows=$(awk '/^    [a-z]/ && $1 != "kinhin" { print }' "$help_src" || true)

heads=$(
    {
        printf '%s\n' "$catalog_words" | awk '$1 == "H" { print $2 }'
        printf '%s\n' "$help_rows" | awk '{ print $1 }'
    } | grep -E '^[a-z][a-z0-9-]*$' | sort -u
)

pairs=$(
    {
        printf '%s\n' "$catalog_words" | awk '$1 == "P" { print $2 " " $3 }'
        printf '%s\n' "$help_rows" | awk '{ print $1 " " $2 }'
    } | grep -E '^[a-z][a-z0-9-]* [a-z][a-z0-9-]*$' | sort -u
)

# MARK: - Checks

status=0
skills_checked=0
commands_checked=0

err() { # err <file> <line> <message>
    echo "::error file=$1,line=$2::skills lint — $3"
    echo "  $1:$2: $3"
    status=1
}

for file in "${skills[@]}"; do
    dir=$(basename "$(dirname "$file")")
    skills_checked=$((skills_checked + 1))

    # --- frontmatter ---
    if [[ $(sed -n '1p' "$file") != "---" ]]; then
        err "$file" 1 "must start with a --- frontmatter block"
        continue
    fi
    close_ln=$(awk 'NR > 1 && $0 == "---" { print NR; exit }' "$file")
    if [[ -z $close_ln ]]; then
        err "$file" 1 "frontmatter is never closed with ---"
        continue
    fi
    fm=$(sed -n "2,$((close_ln - 1))p" "$file")

    name_ln=$(printf '%s\n' "$fm" | grep -n '^name:' | head -1 | cut -d: -f1 || true)
    if [[ -z $name_ln ]]; then
        err "$file" 2 "frontmatter needs a name: line"
    elif [[ $(printf '%s\n' "$fm" | sed -n "${name_ln}p" | sed 's/^name:[[:space:]]*//') != "$dir" ]]; then
        err "$file" $((name_ln + 1)) "name: must equal its directory name ($dir)"
    fi

    desc_ln=$(printf '%s\n' "$fm" | grep -n '^description:' | head -1 | cut -d: -f1 || true)
    if [[ -z $desc_ln ]]; then
        err "$file" 3 "frontmatter needs a description: line"
    elif [[ -z $(printf '%s\n' "$fm" | sed -n "${desc_ln}p" | sed 's/^description:[[:space:]]*//') ]]; then
        err "$file" $((desc_ln + 1)) "description: must not be empty"
    fi

    # --- command drift: backticked `kinhin …` references, line by line ---
    line_numbers=$(grep -n '`kinhin ' "$file" | cut -d: -f1 || true)
    for ln in $line_numbers; do
        line=$(sed -n "${ln}p" "$file")
        refs=$(printf '%s\n' "$line" | grep -oE '`kinhin [^`]+`' || true)
        while IFS= read -r ref; do
            [[ -n $ref ]] || continue
            cmd=${ref#\`}
            cmd=${cmd%\`}
            w1=$(printf '%s' "$cmd" | awk '{ print $2 }')
            w2=$(printf '%s' "$cmd" | awk '{ print $3 }')
            commands_checked=$((commands_checked + 1))

            if ! grep -qE '^kinhin [a-z]' <<< "$cmd"; then
                continue # placeholders/flags (`kinhin <command> --help`)
            fi
            # Here-strings, not `printf | grep -q`: grep -q exits at the first match, the
            # writer can then die of SIGPIPE, and pipefail turns a match into a miss.
            if ! grep -Fxq "$w1" <<< "$heads"; then
                err "$file" "$ln" "unknown command '$w1' (not in CommandCatalog.swift or kinhin help)"
                continue
            fi
            if [[ $w1 == help ]]; then
                continue # `help <topic>`: accepted, prints the full screen
            fi
            if grep -qE '^[a-z][a-z0-9-]*$' <<< "$w2" &&
                ! grep -Fxq "$w1 $w2" <<< "$pairs"; then
                err "$file" "$ln" "unknown command '$w1 $w2' (not in kinhin help)"
            fi
        done <<< "$refs"
    done
done

if [[ $status -eq 0 ]]; then
    echo "skills lint: clean ($skills_checked skills, $commands_checked kinhin references)"
fi
exit "$status"
