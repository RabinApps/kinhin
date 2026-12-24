trap '' HUP
echo $$ > {{pid_file}}
{{command}}
