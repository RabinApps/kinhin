//! The shape of the RPC method table; its rows are [`METHODS`].

use crate::rpc::{METHODS, RpcMethod};

/// How the daemon serves one RPC method.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct MethodSpec {
    /// The method.
    pub method: RpcMethod,
    /// The daemon runs it through its serial gate, one at a time.
    pub gated: bool,
    /// The request payload, or `None` when the method takes nothing.
    pub request: Option<PayloadSpec>,
    /// The response payload, or `None` when the method answers nothing.
    pub response: Option<PayloadSpec>,
}

/// One payload of a method.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct PayloadSpec {
    /// The type's name in `docs/schema/rpc.schema.json`, such as `VMRecord`.
    pub type_name: &'static str,
    /// The payload may be left out.
    pub optional: bool,
}

impl PayloadSpec {
    /// A payload that is always sent.
    #[must_use]
    pub const fn required(type_name: &'static str) -> Self {
        Self {
            type_name,
            optional: false,
        }
    }

    /// A payload that may be left out.
    #[must_use]
    pub const fn optional(type_name: &'static str) -> Self {
        Self {
            type_name,
            optional: true,
        }
    }
}

/// The table row for `method`, or `None` for a method this version does not know.
#[must_use]
pub fn method_spec(method: &RpcMethod) -> Option<&'static MethodSpec> {
    METHODS.iter().find(|spec| spec.method == *method)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn describes_a_gated_method_with_a_request() {
        let spec = method_spec(&RpcMethod::DeleteVm).unwrap();
        assert!(spec.gated);
        assert_eq!(spec.request, Some(PayloadSpec::required("VMDeleteRequest")));
        assert_eq!(spec.response, None);
    }

    #[test]
    fn describes_optional_payloads() {
        let status = method_spec(&RpcMethod::Status).unwrap();
        assert!(!status.gated);
        assert_eq!(status.request, Some(PayloadSpec::optional("StatusRequest")));
        assert_eq!(status.response, Some(PayloadSpec::required("FleetStatus")));

        let detail = method_spec(&RpcMethod::PipelineDetail).unwrap();
        assert_eq!(detail.response, Some(PayloadSpec::optional("PipelineDetail")));
    }

    #[test]
    fn has_a_row_for_every_known_method_and_none_for_others() {
        assert_eq!(METHODS.len(), RpcMethod::KNOWN.len());
        for method in RpcMethod::KNOWN {
            assert!(method_spec(method).is_some(), "{method:?} has no row");
        }
        assert_eq!(method_spec(&RpcMethod::Unknown("teleport".to_owned())), None);
    }
}
