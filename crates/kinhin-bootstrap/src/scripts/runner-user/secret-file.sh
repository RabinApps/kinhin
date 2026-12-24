rm -f "$kinhin_template_home/.kinhin-stage-{{index}}"
(umask 077; printf '%s' {{secret}} > "$kinhin_template_home/.kinhin-stage-{{index}}")
if ! kinhin_as {{user}} sh -c 'umask 077; rm -f "$1" && cat > "$1"' sh {{path}} < "$kinhin_template_home/.kinhin-stage-{{index}}"; then rm -f "$kinhin_template_home/.kinhin-stage-{{index}}"; exit 1; fi
rm -f "$kinhin_template_home/.kinhin-stage-{{index}}"
