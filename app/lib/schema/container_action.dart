/// What can be done with a container.
enum ContainerAction {
  /// Starts it.
  start,

  /// Stops it.
  stop,

  /// Stops and starts it.
  restart,

  /// Removes it. One that runs is stopped first.
  delete,
}
