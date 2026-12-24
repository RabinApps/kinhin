cd {{directory}}
{{write_secret}}
kinhin_as {{user}} /bin/bash -c {{command}} bash {{secret_file}} {{arguments}} >/dev/null 2>&1 </dev/null &
kinhin_pid_{{index}}=$!
kinhin_pid_file_{{index}}="$PWD"/{{pid_file}}
