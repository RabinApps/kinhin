import 'package:kinhin_schema/kinhin_schema.dart';

/// The machine the daemon runs on: its answer to `host_info`. The app asks this and never decides from its own system
/// what a host can do.
///
/// `setupComplete` is false until the setup wizard was finished, `setupProblem` says why there is no engine, and `runtimes` are those that can work there: the cards
/// of others are left out.
typedef HostInfo = HostInfoReply;

/// The system a daemon runs on. It may be one that this app does not know, which then counts as neither a Mac nor
/// Windows.
typedef HostSystem = HostInfoReplySystem;
