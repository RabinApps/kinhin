//! `kinhin runtimes size`: how much of the machine a job gets. `SizingConfigEditor`.

use kinhin_domain::RuntimeId;

use super::entries::pools;
use super::surgery::Document;
use super::{Edit, EditError, EntryList, Setting, Values, edit};

/// The new size of a VM or a container. What is not given stays.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct NewSize {
    /// CPUs.
    pub cpus: Option<i64>,
    /// Memory in GB.
    pub memory_gb: Option<i64>,
}

/// Gives the VMs or containers of `runtime` another size, or those of one of its named pools.
///
/// # Errors
///
/// When there is nothing to resize or the size is too small, or if the edit cannot be made.
pub fn resize(text: &str, runtime: RuntimeId, pool: Option<&str>, size: NewSize) -> Result<String, EditError> {
    let invalid = |problem: String| Err(EditError::Validation(problem));
    let unsupported = |problem: String| Err(EditError::Unsupported(problem));
    let least = if runtime == RuntimeId::Docker { 1 } else { 2 };
    if size == NewSize::default() {
        return invalid("give the CPUs, the memory, or both".to_owned());
    }
    if size.cpus.is_some_and(|cpus| cpus < 1) {
        return invalid("CPUs must be at least 1".to_owned());
    }
    if size.memory_gb.is_some_and(|memory| memory < least) {
        return invalid(format!("memory must be at least {least} GB"));
    }
    if let Some(name) = pool {
        if runtime != RuntimeId::AppleContainer {
            return unsupported("only Apple container has named pools".to_owned());
        }
        let pool = Edit::Update {
            list: EntryList::ContainerPools,
            name: name.to_owned(),
            new_name: None,
            values: values(size, "cpus", "memory_gb"),
        };
        return edit(text, &[pool]);
    }
    let values = match runtime {
        RuntimeId::Tart => values(size, "vm.cpu", "vm.memory_gb"),
        RuntimeId::Docker => values(size, "docker.cpus", "docker.memory_gb"),
        RuntimeId::HyperV => values(size, "hyperv.cpus", "hyperv.memory_gb"),
        RuntimeId::AppleContainer => {
            let names = pools(&Document::read(text)?);
            if !names.is_empty() {
                let names = names.join(", ");
                return unsupported(format!(
                    "Apple container has named pools ({names}); choose one with --pool"
                ));
            }
            values(size, "container.cpus", "container.memory_gb")
        }
        RuntimeId::Host => return unsupported("host jobs run on this machine itself and have no size".to_owned()),
    };
    edit(text, &[Edit::Set(values)])
}

fn values(size: NewSize, cpus: &str, memory: &str) -> Values {
    let values = [(cpus, size.cpus), (memory, size.memory_gb)];
    let given = values.into_iter().filter(|(_, number)| number.is_some());
    given
        .map(|(key, number)| (key.to_owned(), number.map(Setting::Number)))
        .collect()
}
