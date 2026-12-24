/// Who installed the `kinhin` at [path], a path of macOS or Linux; null when that is not known. `InstallSource.classify`.
String? installerOf(String path) {
  if (path.contains('/Cellar/kinhin-cli/')) return 'brew formula';
  final [prefix, ...packages] = path.split('/lib/node_modules/');
  // Inside a project, or in the store of pnpm, it is not npm's to look after.
  final isGlobal = packages.length == 1 && !prefix.contains('/node_modules') && !path.contains('/.pnpm/');
  if (isGlobal && packages.single.startsWith(RegExp('@kinhin/cli|kinhin-cli'))) return 'npm';
  return RegExp(r'/kinhin/versions/[^/]+/kinhin$').hasMatch(path) ? 'managed CLI' : null;
}
