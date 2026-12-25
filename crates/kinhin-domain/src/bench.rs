//! What a benchmark is asked for and what it measured. A report is stored as it is sent, in Swift too, so both use the types
//! of the schema.

pub use kinhin_schema::rpc::{
    BenchmarkOptions, BenchmarkOptionsIntensity, BenchmarkOptionsSuite, BenchmarkOutcome, BenchmarkProgress,
    BenchmarkReport, BenchmarkReportHost, BenchmarkReportSetup, BenchmarkStep, BenchmarkSuiteResult, RuntimeId,
    ToolchainBenchRow,
};
