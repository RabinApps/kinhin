cd {{directory}}
printf '%s' {{secret}} | kinhin_start {{user}} bash -c {{command}} bash {{arguments}} >/dev/null 2>&1 &
pid_{{offset}}=$!
