//! The names of everything kinhin records, which are the same as in `Telemetry.swift` and `TelemetryErrors.swift`:
//! dashboards know them. A test compares them.

/// Makes an enum whose cases have names.
macro_rules! names {
    ($(#[$about:meta])* $name:ident { $($(#[$doc:meta])* $case:ident = $text:literal,)+ }) => {
        $(#[$about])*
        #[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
        pub enum $name {
            $($(#[$doc])* $case,)+
        }

        impl $name {
            /// All of them.
            pub const ALL: &[Self] = &[$(Self::$case),+];

            /// Its name in what is sent.
            #[must_use]
            pub const fn as_str(self) -> &'static str {
                match self {
                    $(Self::$case => $text,)+
                }
            }
        }
    };
}

names! {
    /// Something that is counted.
    Counter {
        /// Jobs that a runner took.
        JobsPickedUp = "kinhin.jobs.picked_up",
        /// Jobs that ended, with their result.
        JobsCompleted = "kinhin.jobs.completed",
        /// Warm instances that were given a job. This engine keeps none.
        WarmClaims = "kinhin.warm_pool.claims",
        /// Warm instances that were given up. This engine keeps none.
        WarmEvictions = "kinhin.warm_pool.evictions",
        /// Repairs that ended.
        HealingActions = "kinhin.healing.actions",
        /// Requests to the API of a forge.
        ForgeRequests = "kinhin.forge.api.requests",
        /// What went wrong in kinhin itself.
        Errors = "cicd.system.errors",
        /// Telemetry that could not be sent.
        ExportFailures = "kinhin.telemetry.export.failures",
        /// Passes of the engine that failed.
        ReconcileErrors = "kinhin.reconcile.errors",
        /// Instances that never got a runner online.
        SpawnFailures = "kinhin.spawn.failures",
        /// Images that were made.
        ImageBakes = "kinhin.image.bakes",
        /// Times a cache was cleaned up. This engine cleans none by itself.
        CachePrunes = "kinhin.cache.prunes",
    }
}

names! {
    /// Something that takes time, in seconds.
    Histogram {
        /// The time until an instance works, by phase.
        PhaseDuration = "kinhin.runner.provision.duration",
        /// The time to remove an instance.
        TeardownDuration = "kinhin.runner.teardown.duration",
        /// The time of one pass of the engine.
        ReconcileDuration = "kinhin.reconcile.duration",
        /// The time a job waited for a runner.
        QueueWait = "kinhin.job.queue_wait.duration",
        /// The time a job ran.
        RunDuration = "cicd.pipeline.run.duration",
        /// The time to make an image.
        ImageBakeDuration = "kinhin.image.bake.duration",
    }
}

names! {
    /// Something there is more or less of. Sizes are in bytes, times in seconds.
    Gauge {
        /// The instances, by what they do.
        Workers = "cicd.worker.count",
        /// The jobs that wait, by account.
        QueueDepth = "kinhin.queue.depth",
        /// The jobs that wait, by where they are going to run.
        QueueDepthByPool = "kinhin.queue.pool.depth",
        /// How long the oldest job has waited.
        QueueAge = "kinhin.queue.age",
        /// The instances the queue needs.
        FleetDesired = "kinhin.fleet.desired",
        /// The instances there are.
        FleetActive = "kinhin.fleet.active",
        /// The most instances there may be.
        PoolCapacity = "kinhin.pool.capacity",
        /// 1 during a pause.
        FleetPaused = "kinhin.fleet.paused",
        /// 1 while the engine runs.
        FleetRunning = "kinhin.fleet.running",
        /// The warm instances. This engine keeps none.
        WarmSize = "kinhin.warm_pool.size",
        /// The jobs that run.
        JobsActive = "cicd.pipeline.run.active",
        /// The share of its processors that a runner uses.
        RunnerCpu = "kinhin.runner.cpu.utilization",
        /// The memory the runners use.
        RunnerMemoryUsage = "kinhin.runner.memory.usage",
        /// The memory the runners may use.
        RunnerMemoryLimit = "kinhin.runner.memory.limit",
        /// The share of its processors that this machine uses.
        HostCpu = "kinhin.host.cpu.utilization",
        /// The memory this machine uses.
        HostMemoryUsage = "kinhin.host.memory.usage",
        /// The memory this machine has.
        HostMemoryLimit = "kinhin.host.memory.limit",
        /// The free disk space.
        HostDiskFree = "kinhin.host.disk.free",
        /// The share of one processor that kinhin uses.
        ProcessCpu = "process.cpu.utilization",
        /// The memory kinhin uses.
        ProcessMemory = "process.memory.usage",
        /// The requests a forge still allows.
        RateLimitRemaining = "kinhin.forge.rate_limit.remaining",
        /// The requests a forge allows in all.
        RateLimitLimit = "kinhin.forge.rate_limit.limit",
        /// The repairs that wait for approval.
        HealingPending = "kinhin.healing.awaiting_approval",
        /// Always 1, with the version.
        BuildInfo = "kinhin.build.info",
        /// How long the engine has existed.
        DaemonUptime = "kinhin.daemon.uptime",
        /// When the last pass of the engine ended.
        ReconcileLastSuccess = "kinhin.reconcile.last_success",
        /// What holds back new instances.
        SpawnHeld = "kinhin.spawn.held",
        /// The size of a cache. This engine measures none.
        CacheSize = "kinhin.cache.size",
        /// The disk space of the runners. This engine does not measure it.
        RunnerDiskUsage = "kinhin.runner.disk.usage",
    }
}

names! {
    /// The part of an instance's life that something is about.
    Phase {
        /// It is made.
        Provision = "provision",
        /// It starts.
        BootReady = "boot_ready",
        /// Its runner registers.
        Registration = "registration",
        /// Its job runs.
        Run = "run",
        /// It is removed.
        Teardown = "teardown",
    }
}

impl Phase {
    /// Its value of [`attribute::PHASE`], which says what happens instead of which span it is.
    #[must_use]
    pub const fn metric_name(self) -> &'static str {
        match self {
            Self::Provision => "clone",
            Self::BootReady => "boot",
            Self::Registration => "register",
            Self::Run => "run",
            Self::Teardown => "teardown",
        }
    }
}

names! {
    /// What went wrong, for [`attribute::ERROR_TYPE`]. Never the text of an error, which can say anything.
    ErrorType {
        /// An instance could not be made.
        CloneFailure = "clone_failed",
        /// An instance did not start in time.
        BootTimeout = "boot_timeout",
        /// An instance cannot be reached.
        SshUnreachable = "ssh_unreachable",
        /// A runner could not be registered.
        RegistrationFailure = "registration_failed",
        /// A runner registered and never came online.
        RunnerNotRegistered = "runner_not_registered",
        /// An instance is gone although it had work.
        InstanceLost = "instance_lost",
        /// A forge did not answer as it should.
        ForgeApiFailure = "forge_api",
        /// A forge takes no more requests for now.
        RateLimited = "rate_limited",
        /// An instance could not be removed.
        TeardownFailure = "teardown_failed",
        /// Something else.
        Unknown = "unknown",
    }
}

names! {
    /// The part of kinhin that something went wrong in.
    Component {
        /// The life of an instance.
        Lifecycle = "lifecycle",
        /// The loop of the engine.
        Reconcile = "reconcile",
        /// The requests to a forge.
        Forge = "forge",
        /// Docker, or whatever else runs instances.
        Runtime = "runtime",
        /// The repairs.
        Healing = "healing",
        /// The measuring of what is in use.
        Usage = "usage",
    }
}

/// The names of what metrics are counted by, and spans and log lines say about themselves.
pub mod attribute {
    /// Where an instance runs.
    pub const POOL: &str = "kinhin.pool";
    /// The named pool of Apple containers. This engine has none.
    pub const CONTAINER_POOL: &str = "kinhin.container.pool";
    /// The image of an instance.
    pub const IMAGE: &str = "kinhin.image";
    /// The account of an instance, or the forge.
    pub const FORGE: &str = "kinhin.forge";
    /// The account.
    pub const ACCOUNT: &str = "kinhin.account";
    /// The labels of a runner, sorted.
    pub const LABELS: &str = "kinhin.runner.labels";
    /// What an instance does.
    pub const STATE: &str = "cicd.worker.state";
    /// A [`Phase`](super::Phase), by its metric name.
    pub const PHASE: &str = "kinhin.runner.phase";
    /// How a job went.
    pub const RESULT: &str = "cicd.pipeline.result";
    /// The workflow of a job.
    pub const WORKFLOW: &str = "cicd.pipeline.name";
    /// The repository of a job.
    pub const REPOSITORY: &str = "vcs.repository.name";
    /// An [`ErrorType`](super::ErrorType).
    pub const ERROR_TYPE: &str = "error.type";
    /// A [`Component`](super::Component).
    pub const COMPONENT: &str = "cicd.system.component";
    /// The class of an HTTP status, such as `2xx`, or `error`.
    pub const STATUS_CLASS: &str = "http.response.status_class";
    /// How a repair went.
    pub const HEALING_RESULT: &str = "kinhin.healing.result";
    /// The version of kinhin.
    pub const VERSION: &str = "service.version";
    /// Why new instances are held back.
    pub const HOLD_REASON: &str = "kinhin.spawn.hold_reason";
    /// Whether something worked: `success` or `failure`. On a trace, how the instance ended.
    pub const OUTCOME: &str = "kinhin.result";
    /// Which cache.
    pub const CACHE: &str = "kinhin.cache";
    /// An instance.
    pub const INSTANCE: &str = "kinhin.vm.id";
    /// The name of a runner.
    pub const RUNNER: &str = "kinhin.runner.name";
    /// The forge's id of a job.
    pub const JOB_ID: &str = "kinhin.job.id";
    /// The job of a log line.
    pub const JOB_NAME: &str = "kinhin.job.name";
    /// The forge's id of the run a job is part of.
    pub const RUN_ID: &str = "cicd.pipeline.run.id";
    /// How often that run was started.
    pub const RUN_ATTEMPT: &str = "kinhin.run.attempt";
    /// The name of a job or a step.
    pub const TASK: &str = "cicd.pipeline.task.name";
    /// Who measured a time: `provider` for the forge, `guest` for the instance.
    pub const SOURCE: &str = "kinhin.source";
    /// The component of a log line.
    pub const LOG_COMPONENT: &str = "kinhin.component";
}
