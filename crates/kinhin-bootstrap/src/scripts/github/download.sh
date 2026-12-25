# No runner template in this guest: download runner v{{version}} instead of aborting.
rm -rf "$kinhin_template_home/.kinhin-runner-download-{{index}}"
mkdir -p "$kinhin_template_home/.kinhin-runner-download-{{index}}"
cd "$kinhin_template_home/.kinhin-runner-download-{{index}}"
if [ "$(uname -s)" = Linux ]; then
{{linux}}
else
{{macos}}
fi
tar xzf runner.tar.gz
rm -f runner.tar.gz
cd - >/dev/null
$kinhin_sudo cp -a "$kinhin_template_home/.kinhin-runner-download-{{index}}"/. {{directory}}/
rm -rf "$kinhin_template_home/.kinhin-runner-download-{{index}}"
