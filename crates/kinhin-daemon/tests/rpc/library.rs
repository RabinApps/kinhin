//! The `library_*` methods and their jobs as calls.

use kinhin_daemon::{Call, LibraryCall, MachineJob, SaveAsked, UseAsked};
use kinhin_features::recipes::{RecipeGuest, RecipeSource};
use kinhin_schema::rpc::{LibraryDeleteRequest, LibraryImageRequest, RpcMethod};
use serde_json::{Value, json};

use crate::support::{Daemon, refused, shown};

fn id(text: &str) -> String {
    text.to_owned()
}

fn using(version: Option<u64>) -> UseAsked {
    UseAsked {
        name: id("ci"),
        workspace: id("w"),
        version,
        local_name: Some(id("tools")),
        download: true,
    }
}

fn save(source: RecipeSource, guest: Option<RecipeGuest>) -> Call {
    Call::JobStart(MachineJob::SaveLibraryImage(Box::new(SaveAsked {
        source,
        guest,
        name: id("ci"),
        workspace: id("w"),
        with_image: true,
        allow_secrets: false,
        force: true,
    })))
}

fn saving(source: &Value, guest: &Value) -> Value {
    json!({"kind": "save_library_image", "save": {
        "source": source, "guest": guest, "name": "ci", "workspace": "w", "withImage": true, "allowSecrets": false,
        "force": true,
    }})
}

pub fn calls() -> Vec<(RpcMethod, Option<Value>, Call)> {
    let library = |method, payload, call| (method, payload, Call::Library(call));
    let plan = json!({"name": "ci", "workspace": "w", "localName": "tools", "download": true});
    vec![
        library(RpcMethod::Library, None, LibraryCall::Overview { workspace: None }),
        library(
            RpcMethod::Library,
            Some(json!({"workspace": "w"})),
            LibraryCall::Overview {
                workspace: Some(id("w")),
            },
        ),
        library(RpcMethod::LibrarySignIn, None, LibraryCall::SignIn),
        library(RpcMethod::LibrarySignInStatus, None, LibraryCall::SignInStatus),
        library(RpcMethod::LibrarySignInCancel, None, LibraryCall::CancelSignIn),
        library(RpcMethod::LibrarySignOut, None, LibraryCall::SignOut),
        library(
            RpcMethod::LibraryImage,
            Some(json!({"name": "ci", "workspace": "w", "version": 2})),
            LibraryCall::Image(LibraryImageRequest {
                name: id("ci"),
                version: Some(2),
                workspace: id("w"),
            }),
        ),
        library(
            RpcMethod::LibraryDelete,
            Some(json!({"name": "ci", "workspace": "w"})),
            LibraryCall::Delete(LibraryDeleteRequest {
                image_of_version: None,
                name: id("ci"),
                workspace: id("w"),
            }),
        ),
        library(
            RpcMethod::LibrarySavePlan,
            Some(json!({"source": {"runtime": "tart", "name": "xcode"}, "guest": "macos"})),
            LibraryCall::PlanSave {
                source: RecipeSource::Tart(id("xcode")),
                guest: Some(RecipeGuest::MacOs),
            },
        ),
        library(RpcMethod::LibraryUsePlan, Some(plan), LibraryCall::PlanUse(using(None))),
        (
            RpcMethod::JobStart,
            Some(saving(
                &json!({"runtime": "appleContainer", "name": "small"}),
                &json!("linux"),
            )),
            save(
                RecipeSource::Container {
                    pool: Some(id("small")),
                },
                Some(RecipeGuest::Linux),
            ),
        ),
        (
            RpcMethod::JobStart,
            Some(saving(&json!({"runtime": "tart"}), &Value::Null)),
            save(RecipeSource::MainTart, None),
        ),
        (
            RpcMethod::JobStart,
            Some(saving(&json!({"runtime": "docker"}), &Value::Null)),
            save(RecipeSource::Docker, None),
        ),
        (
            RpcMethod::JobStart,
            Some(json!({"kind": "use_library_image", "use": {
                "name": "ci", "workspace": "w", "version": 3, "localName": "tools", "download": true, "build": true,
                "confirmation": "c",
            }})),
            Call::JobStart(MachineJob::UseLibraryImage {
                asked: Box::new(using(Some(3))),
                build: true,
                confirmation: id("c"),
            }),
        ),
    ]
}

#[tokio::test]
async fn what_this_version_does_not_know_is_refused_with_a_hint() {
    let daemon = Daemon::start();
    let source =
        r#"expected {"source": {"runtime": "tart|appleContainer|docker", "name"?: "..."}, "guest"?: "macos|linux"}"#;
    let recipe = json!({"name": "ci"});
    let version = json!({"name": "ci", "workspace": "w", "version": -1, "download": false});
    for (method, payload, hint) in [
        (
            RpcMethod::LibraryImage,
            recipe.clone(),
            r#"expected {"name": "...", "workspace": "...", "version"?: 1}"#,
        ),
        (
            RpcMethod::LibraryDelete,
            recipe,
            r#"expected {"name": "...", "workspace": "...", "imageOfVersion"?: 1}"#,
        ),
        (
            RpcMethod::LibrarySavePlan,
            json!({"source": {"runtime": "host"}}),
            source,
        ),
        (
            RpcMethod::LibrarySavePlan,
            json!({"source": {"runtime": "quantum"}}),
            source,
        ),
        (
            RpcMethod::LibrarySavePlan,
            json!({"source": {"runtime": "docker"}, "guest": "plan9"}),
            source,
        ),
        (
            RpcMethod::LibraryUsePlan,
            version.clone(),
            r#"expected {"name": "...", "workspace": "...", "version"?: 1, "localName"?: "...", "download": false}"#,
        ),
    ] {
        let response = daemon.call(method.clone(), Some(payload)).await.unwrap();
        assert_eq!(shown(&response), refused(hint), "{method:?}");
    }
    let mut late = version;
    late["build"] = json!(false);
    late["confirmation"] = json!("c");
    for payload in [
        json!({"kind": "use_library_image"}),
        json!({"kind": "use_library_image", "use": late}),
        json!({"kind": "save_library_image"}),
        saving(&json!({"runtime": "host"}), &Value::Null),
        saving(&json!({"runtime": "docker"}), &json!("plan9")),
    ] {
        let response = daemon.call(RpcMethod::JobStart, Some(payload.clone())).await.unwrap();
        assert!(shown(&response).to_string().contains("save_library_image"), "{payload}");
    }
}
