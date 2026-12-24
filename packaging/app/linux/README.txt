kinhin @VERSION@ for Linux

  ./kinhin_app         the app
  ./kinhin --help      the command

Keep this folder together, and put it where it can stay (~/.local/opt, for example) before you install the daemon: its
service runs the command from here. For a newer version, replace the content of the folder.

The app needs GTK 3, which every desktop has. Jobs run in Docker. More: https://kinhin.dev
