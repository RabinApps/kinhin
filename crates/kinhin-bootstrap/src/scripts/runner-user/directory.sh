{{create_user}}
if [ "$(uname -s)" = Linux ]; then runner_group="$(id -gn)"; else runner_group={{user}}; fi
{{copy_toolchains}}
kinhin_cache_dirs {{user}} || exit 1
