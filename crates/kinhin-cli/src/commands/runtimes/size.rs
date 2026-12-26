//! `runtimes size`. `RuntimesCommand+Size.swift`.

use kinhin_config::{Config, Container, NewSize};
use kinhin_daemon::{Client, Workshop};
use kinhin_domain::RuntimeId;
use serde::Serialize;

use super::{reload, unchangeable};
use crate::arguments::Size;
use crate::failure::{Failure, USAGE};
use crate::output::Output;

/// The size of the instances of a runtime, or of one of its pools.
#[derive(Serialize)]
struct Row {
    cpus: i64,
    #[serde(rename = "memoryGB")]
    memory_gb: i64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pool: Option<String>,
    runtime: &'static str,
}

/// Shows every size, or changes one and has a daemon that runs use it. Exits with 2 when the change cannot be.
pub(super) async fn run(workshop: &Workshop, client: &Client, asked: Size, output: &mut Output) -> Result<u8, Failure> {
    let Size {
        runtime,
        pool,
        cpu,
        memory,
        json,
    } = asked;
    let size = NewSize {
        cpus: number("--cpu", cpu.as_deref())?,
        memory_gb: number("--memory", memory.as_deref())?,
    };
    let Some(name) = runtime else {
        if pool.is_some() || size != NewSize::default() {
            let text = "usage: kinhin runtimes size [<tart|appleContainer|docker|hyperV> [--pool <name>] [--cpu <n>] \
                        [--memory <GB>]]";
            return Err(wrong(text));
        }
        let rows = rows(&workshop.config().map_err(unchangeable)?);
        if json {
            output.print_json(&rows);
        } else {
            for row in &rows {
                output.print(&line(row));
            }
        }
        return Ok(0);
    };
    let runtime = RuntimeId::from_raw(&name).ok_or_else(|| {
        wrong(format!(
            "unknown runtime '{name}' — expected tart, appleContainer, docker or hyperV"
        ))
    })?;
    workshop.config().map_err(unchangeable)?;
    let resized = workshop.resize_instances(runtime, pool.clone(), size).await;
    resized.map_err(|why| wrong(why.into_reason()))?;
    let name = runtime.as_str();
    if json {
        // Somebody else can have changed the file meanwhile.
        let mut rows = workshop.config().iter().flat_map(rows).collect::<Vec<_>>().into_iter();
        output.print_json(&rows.find(|row| row.runtime == name && row.pool == pool));
    } else {
        output.print(&changed(name, pool.as_deref(), size));
        output.print("  running instances keep their size; new ones use this one");
    }
    match reload(client).await {
        Some(Ok(())) if !json => output.print("  daemon notified — config reloaded"),
        Some(Err(why)) => output.warn(&format!("saved, but the daemon did not accept the reload — {why}")),
        None | Some(Ok(())) => {}
    }
    Ok(0)
}

fn changed(runtime: &str, pool: Option<&str>, size: NewSize) -> String {
    let pool = pool.map(|pool| format!(" pool {pool}")).unwrap_or_default();
    let values = [
        size.cpus.map(|cpus| format!("{cpus} CPUs")),
        size.memory_gb.map(|memory| format!("{memory} GB")),
    ];
    let values: Vec<_> = values.into_iter().flatten().collect();
    format!("✓ {runtime}{pool}: {}", values.join(", "))
}

fn wrong(text: impl Into<String>) -> Failure {
    Failure::new(text, USAGE)
}

fn number(flag: &str, text: Option<&str>) -> Result<Option<i64>, Failure> {
    let number = text.map(str::parse).transpose();
    number.map_err(|_| wrong(format!("{flag} takes a whole number")))
}

/// Tart, then each Apple container pool, Docker and Hyper-V, as far as the config has them.
fn rows(config: &Config) -> Vec<Row> {
    let row = |runtime: RuntimeId, pool: Option<&String>, cpus, memory_gb| Row {
        cpus,
        memory_gb,
        pool: pool.cloned(),
        runtime: runtime.as_str(),
    };
    let vm = &config.vm;
    let tart = config
        .tart_enabled
        .then(|| row(RuntimeId::Tart, None, vm.cpu, vm.memory_gb));
    let pools = config.container.iter().flat_map(Container::pools);
    let pools = pools.map(|pool| row(RuntimeId::AppleContainer, pool.name.as_ref(), pool.cpus, pool.memory_gb));
    let docker = config.docker.iter();
    let docker = docker.map(|docker| row(RuntimeId::Docker, None, docker.cpus, docker.memory_gb));
    let hyperv = config.hyperv.iter();
    let hyperv = hyperv.map(|hyperv| row(RuntimeId::HyperV, None, hyperv.cpus, hyperv.memory_gb));
    tart.into_iter().chain(pools).chain(docker).chain(hyperv).collect()
}

fn line(row: &Row) -> String {
    let pool = row.pool.as_ref().map(|pool| format!(" ({pool})"));
    let name = format!("{}{}", row.runtime, pool.unwrap_or_default());
    format!("  {name:32} {} CPUs, {} GB", row.cpus, row.memory_gb)
}

#[cfg(test)]
mod tests {
    use kinhin_domain::HostOs;

    use super::*;
    use crate::commands::runtimes::show::tests::config;

    /// What a Mac shows, on every system. `scripts/golden/expected/runtimes.txt`
    #[test]
    fn every_size_has_a_line() {
        let lines = |more: &str| {
            let config = config(HostOs::MacOs, &format!("vm: {{cpu: 1, memory_gb: 2}}\n{more}"));
            rows(&config).iter().map(line).collect::<Vec<_>>()
        };
        let tart = "  tart                             1 CPUs, 2 GB";
        assert_eq!(lines(""), [tart]);
        let all = "container: {pools: {big: {image: a, cpus: 8, memory_gb: 16}}}\n\
                   docker: {image: b, cpus: 3, memory_gb: 4}";
        assert_eq!(
            lines(all),
            [
                tart,
                "  appleContainer (big)             8 CPUs, 16 GB",
                "  docker                           3 CPUs, 4 GB",
            ]
        );
    }

    #[test]
    fn hyper_v_vms_have_a_line_on_windows() {
        let config = config(
            HostOs::Windows,
            "hyperv: {image: 'C:\\base.vhdx', cpus: 6, memory_gb: 12}",
        );
        let lines: Vec<_> = rows(&config).iter().map(line).collect();
        assert_eq!(lines, ["  hyperV                           6 CPUs, 12 GB"]);
    }

    #[test]
    fn a_change_names_the_pool() {
        let size = NewSize {
            cpus: Some(2),
            memory_gb: Some(4),
        };
        assert_eq!(
            changed("appleContainer", Some("big"), size),
            "✓ appleContainer pool big: 2 CPUs, 4 GB"
        );
        assert_eq!(changed("tart", None, NewSize { cpus: None, ..size }), "✓ tart: 4 GB");
    }
}
