//! Host mode with real processes. This binary is the tests, and also every program they run: the process that looks
//! after a runner, the runner agent, its jobs, and an engine that crashes. So there is nothing to install on any
//! system.
#![cfg(test)]

mod bench;
mod faults;
mod health;
mod installer;
mod lifecycle;
mod output;
mod programs;
mod registration;
mod removal;
mod survivors;

use std::env;
use std::process::ExitCode;

type Test = (&'static str, fn());

/// Names each function as a test. The functions are async, so each runs on a runtime of its own.
macro_rules! tests {
    ($($(#[$condition:meta])? $module:ident :: $name:ident),* $(,)?) => {
        &[$($(#[$condition])? (concat!(stringify!($module), "::", stringify!($name)), || {
            let runtime = tokio::runtime::Runtime::new().unwrap();
            runtime.block_on($module::$name());
        })),*]
    };
}

const TESTS: &[Test] = tests![
    faults::a_process_that_does_not_do_its_work_is_an_error,
    faults::an_update_can_remove_the_running_program,
    faults::a_runner_that_cannot_start_is_an_error,
    faults::the_disk_can_fail_at_every_step,
    faults::a_folder_that_cannot_be_removed_is_an_error,
    health::it_needs_the_runner_agent,
    health::isolation_is_refused_or_warned_about,
    installer::the_newest_agent_is_installed_and_kept,
    installer::the_pinned_version_stands_in_for_a_feed_that_does_not_answer,
    installer::a_program_that_is_not_the_published_one_is_refused,
    installer::a_download_that_fails_leaves_everything_as_it_was,
    installer::a_download_that_is_cut_off_is_an_error,
    installer::the_disk_can_refuse_the_program,
    installer::windows_on_arm_has_no_agent,
    installer::github_s_runner_is_unpacked_from_its_archive,
    installer::an_archive_that_is_not_a_runner_is_refused,
    installer::github_has_no_pinned_version,
    installer::gitlab_s_runner_is_checked_against_the_list_of_its_release,
    installer::bitbucket_s_runner_comes_with_its_jdk,
    installer::a_part_of_bitbucket_s_runner_that_is_not_the_published_one_is_refused,
    installer::windows_has_no_runner_of_bitbucket,
    installer::a_runner_of_gitlab_that_was_not_published_is_refused,
    lifecycle::a_job_runs_until_its_instance_is_removed,
    lifecycle::a_runner_that_ended_takes_its_jobs_with_it,
    lifecycle::a_runner_that_does_not_end_when_asked_is_killed,
    #[cfg(unix)]
    lifecycle::an_instance_ends_without_the_help_of_its_supervisor,
    lifecycle::read_only_folders_are_removed_too,
    output::it_follows_the_logs_of_every_runner,
    output::only_logs_are_read,
    output::the_logs_of_the_runners_say_whether_they_had_a_job,
    output::it_ends_in_time_and_when_cancelled,
    registration::a_failed_registration_starts_nothing,
    registration::a_registration_that_is_not_what_was_asked_for_starts_nothing,
    registration::a_cancelled_registration_stops,
    registration::it_comes_from_the_request,
    registration::each_github_runner_has_its_own_agent,
    registration::the_runner_of_bitbucket_is_on_macos_and_linux,
    registration::a_runner_gets_its_input_and_time_to_show_that_it_runs,
    removal::a_runner_is_removed_after_its_job,
    removal::a_server_that_does_not_answer_keeps_the_runner,
    survivors::a_job_outlives_kinhin,
    survivors::a_process_with_the_number_of_a_runner_is_left_alone,
    survivors::a_damaged_record_is_no_runner,
    #[cfg(unix)]
    survivors::an_instance_of_the_swift_engine_ends,
    #[cfg(unix)]
    survivors::orphans_end_with_their_instance,
];

fn main() -> ExitCode {
    if programs::run() {
        return ExitCode::SUCCESS;
    }
    // What nextest and `cargo test` ask of a test binary.
    let arguments: Vec<String> = env::args().skip(1).collect();
    let has = |flag: &str| arguments.iter().any(|argument| argument == flag);
    if has("--ignored") {
        return ExitCode::SUCCESS;
    }
    let wanted = arguments.iter().find(|argument| argument.contains("::"));
    for (name, test) in TESTS {
        if has("--list") {
            println!("{name}: test");
        } else if wanted.is_none_or(|wanted| wanted == name) {
            println!("{name}");
            test();
        }
    }
    ExitCode::SUCCESS
}
