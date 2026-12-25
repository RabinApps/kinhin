if [ -d {{from}} ]; then
  $kinhin_sudo mkdir -p {{to}}
  $kinhin_sudo cp -R {{contents}} {{to}}/
else
  $kinhin_sudo mkdir -p "$(dirname {{to}})"
  $kinhin_sudo cp {{from}} {{to}}
fi
$kinhin_sudo chmod -R a+rX,go-w {{to}}
