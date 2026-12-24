/// The settings behind the design's frames, with the names of `config.yaml`. A new map each time, to be changed freely.
Map<String, Object?> demoConfig() => {
  'version': 1,
  'max_runners': 6,
  'min_runners': 1,
  'runners_per_vm': 1,
  'poll_interval': 15,
  'auto_resume': true,
  'autostart': true,
  'base_image': 'macos-tahoe-base:latest',
  'labels': ['self-hosted', 'macos', 'arm64'],
  'warm_pool': 1,
  'image_min_idle': 1,
  'images': [
    {
      'name': 'xcode',
      'labels': ['xcode'],
    },
  ],
  'vm': {'cpu': 4, 'memory_gb': 8, 'ephemeral': true},
  'reserve': {'cpu': 2, 'memory_gb': 4, 'disk_gb': 20},
  'accounts': [
    {'name': 'github', 'forge': 'github', 'scope': 'acme'},
    {'name': 'gitlab', 'forge': 'gitlab', 'scope': 'acme/platform'},
    {'name': 'gitea', 'forge': 'gitea', 'instance': 'https://gitea.example.com', 'scope': 'acme/api'},
    {'name': 'client-b', 'forge': 'github', 'instance': 'https://github.example.com', 'scope': 'client-b'},
  ],
  'runtimes': {
    'default': 'tart',
    'borrow_idle': true,
    'budget': {'tart': 0.5, 'appleContainer': 0.3, 'docker': 0.2},
    'tart': {'enabled': true},
    'routes': [
      {'pattern': 'acme/api', 'runtime': 'appleContainer'},
      {'pattern': 'acme/web@Release Build', 'runtime': 'tart'},
      {'pattern': 'acme/legacy', 'runtime': 'host', 'consent': true},
    ],
  },
  'container': {
    'enabled': true,
    'image': 'kinhin-linux',
    'base_image': 'kinhin-linux:latest',
    'labels': ['self-hosted', 'linux', 'arm64', 'kinhin-container'],
    'cpus': 4,
    'memory_gb': 4,
    'pools': {
      'big': {
        'cpus': 8,
        'memory_gb': 16,
        'max': 2,
        'min_idle': 1,
        'labels': ['big'],
        'image': 'kinhin-big:latest',
      },
      'small': {
        'cpus': 2,
        'memory_gb': 2,
        'max': 4,
        'labels': ['small'],
      },
    },
  },
  'docker': {
    'enabled': true,
    'image': 'kinhin-ci-linux',
    'base_image': 'kinhin-ci-linux:latest',
    'max_slots': 3,
    'min_idle': 2,
    'cpus': 2,
    'memory_gb': 4,
  },
  'projects': [
    {'pattern': 'acme/web', 'repo_file': true, 'isolation': 'shared'},
    {
      'pattern': 'acme/api',
      'toolchains': {
        'specs': ['go@1.23'],
        'stacks': ['backend'],
      },
    },
  ],
  'tasks': [
    {
      'name': 'nightly-backup',
      'run': './scripts/backup.sh --target s3',
      'schedule': {'cron': '0 2 * * *', 'timezone': 'Europe/Berlin'},
      'isolation': 'strict',
      'runtime': 'sandboxed',
      'timeout': '30m',
      'missed': 'run-once',
      'network': ['s3.amazonaws.com', 'github.com'],
      'artifacts': ['dist/*.tar.gz', 'report.json'],
    },
  ],
  'alerts': {
    'enabled': true,
    'min_severity': 'warning',
    'webhooks': [
      {'name': 'slack-ops', 'format': 'slack', 'url': 'https://hooks.slack.com/services/T0/B0/x'},
    ],
  },
  'telemetry': {'enabled': true, 'prometheus_listen': '127.0.0.1:9464'},
};

/// The settings before the first setup: a new file with nothing in it to serve or to run jobs on.
Map<String, Object?> demoSetupConfig() => {
  'version': 1,
  'labels': ['self-hosted', 'macos', 'arm64'],
};
