//! Reading a response without trusting its size. Ported from `BoundedResponse.swift`.

use reqwest::Response;

/// The body, or `None` when it is larger than `limit` bytes. A length the server declares is checked before any of the
/// body is read; a body that declares none, or a wrong one, is cut off as soon as it passes the limit.
pub(super) async fn read(mut response: Response, limit: usize) -> Result<Option<Vec<u8>>, reqwest::Error> {
    let declared = response.content_length().unwrap_or_default();
    if !usize::try_from(declared).is_ok_and(|declared| declared <= limit) {
        return Ok(None);
    }
    let mut body = Vec::new();
    while let Some(chunk) = response.chunk().await? {
        if chunk.len() > limit - body.len() {
            return Ok(None);
        }
        body.extend_from_slice(&chunk);
    }
    Ok(Some(body))
}
