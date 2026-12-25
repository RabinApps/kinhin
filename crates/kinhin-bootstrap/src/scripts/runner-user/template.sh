if [ ! -x '{{directory}}/{{program}}' ]; then
$kinhin_sudo rm -rf '{{directory}}'
$kinhin_sudo mkdir -p '{{directory}}'
{{copy}}
$kinhin_sudo rm -f '{{directory}}'/.runner '{{directory}}'/.runner_migrated '{{directory}}'/.credentials '{{directory}}'/.credentials_migrated '{{directory}}'/.credentials_rsaparams
fi
