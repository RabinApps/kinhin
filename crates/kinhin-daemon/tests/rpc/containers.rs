//! The parameters of `containers_list`, the `container_*` methods, `volume_delete` and `alerts_test`.

use kinhin_daemon::{Call, ContainerAction, ContainerCall};
use kinhin_domain::RuntimeId;
use kinhin_schema::rpc::RpcMethod;
use serde_json::{Value, json};

use crate::support::{Daemon, lines, refused, shown};

const NEEDS_RUNTIME: &str = r#"expected {"runtime"?: "docker" or "appleContainer"}"#;
const NEEDS_CONTAINER: &str = r#"expected {"runtime": "docker" or "appleContainer", "id": "..."}"#;
const NEEDS_VOLUME: &str = r#"expected {"runtime": "docker" or "appleContainer", "name": "..."}"#;

/// Each method with good parameters, and the call it becomes.
pub fn calls() -> Vec<(RpcMethod, Option<Value>, Call)> {
    let list = |runtime| Call::Container(ContainerCall::List { runtime });
    let change = |action| {
        let (runtime, id) = (RuntimeId::AppleContainer, "web".to_owned());
        Call::Container(ContainerCall::Change { action, runtime, id })
    };
    let web = || Some(json!({"runtime": "appleContainer", "id": "web"}));
    vec![
        (RpcMethod::ContainersList, None, list(None)),
        (RpcMethod::ContainersList, Some(json!({})), list(None)),
        (
            RpcMethod::ContainersList,
            Some(json!({"runtime": "docker"})),
            list(Some(RuntimeId::Docker)),
        ),
        (RpcMethod::ContainerStart, web(), change(ContainerAction::Start)),
        (RpcMethod::ContainerStop, web(), change(ContainerAction::Stop)),
        (RpcMethod::ContainerRestart, web(), change(ContainerAction::Restart)),
        (RpcMethod::ContainerDelete, web(), change(ContainerAction::Delete)),
        (
            RpcMethod::VolumeDelete,
            Some(json!({"runtime": "docker", "name": "data"})),
            Call::Container(ContainerCall::DeleteVolume {
                runtime: RuntimeId::Docker,
                name: "data".to_owned(),
            }),
        ),
        (
            RpcMethod::AlertsTest,
            Some(json!({"name": "ops"})),
            Call::AlertsTest { name: "ops".to_owned() },
        ),
        (RpcMethod::CredentialRepair, None, Call::CredentialRepair),
    ]
}

#[tokio::test]
async fn wrong_parameters_change_nothing() {
    let daemon = Daemon::start();
    let ask = async |method: &RpcMethod, payload| shown(&daemon.call(method.clone(), payload).await.unwrap());
    let changes = [
        RpcMethod::ContainerStart,
        RpcMethod::ContainerStop,
        RpcMethod::ContainerRestart,
        RpcMethod::ContainerDelete,
    ];
    for method in changes {
        for wrong in [
            None,
            Some(json!({"id": "web"})),
            Some(json!({"runtime": "docker"})),
            Some(json!({"runtime": "tart", "id": "web"})),
            Some(json!({"runtime": "podman", "id": "web"})),
        ] {
            assert_eq!(ask(&method, wrong).await, refused(NEEDS_CONTAINER));
        }
    }
    for wrong in [
        None,
        Some(json!({"runtime": "docker"})),
        Some(json!({"runtime": "host", "name": "data"})),
    ] {
        assert_eq!(ask(&RpcMethod::VolumeDelete, wrong).await, refused(NEEDS_VOLUME));
    }
    for wrong in [json!({"runtime": 1}), json!({"runtime": "tart"})] {
        assert_eq!(
            ask(&RpcMethod::ContainersList, Some(wrong)).await,
            refused(NEEDS_RUNTIME)
        );
    }
    assert_eq!(
        ask(&RpcMethod::AlertsTest, Some(json!({}))).await,
        refused(r#"expected {"name": "..."}"#)
    );
    assert_eq!(daemon.engine.calls(), []);
    assert!(!lines(&daemon.log).is_empty());
}
