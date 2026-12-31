mkdir -p {{state}}
chmod 700 {{state}}
rm -f {{state}}/exit {{state}}/pid
# This shell stays beside the runner, to write down how it ends.
(trap '' HUP; set +e
