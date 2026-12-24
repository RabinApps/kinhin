//! What may stand in an address as it is. The rest is encoded, so that a value cannot aim the request elsewhere.

use percent_encoding::{AsciiSet, NON_ALPHANUMERIC};

/// What a query value may hold as it is. It cannot add a parameter or end the query.
pub(crate) const QUERY_VALUE: &AsciiSet = &NON_ALPHANUMERIC.remove(b'-').remove(b'.').remove(b'_').remove(b'~');
/// What `URLComponents` leaves as it is in a path.
pub(crate) const PATH: &AsciiSet = &QUERY_VALUE
    .remove(b'!')
    .remove(b'$')
    .remove(b'&')
    .remove(b'\'')
    .remove(b'(')
    .remove(b')')
    .remove(b'*')
    .remove(b'+')
    .remove(b',')
    .remove(b'/')
    .remove(b':')
    .remove(b'=')
    .remove(b'@');
