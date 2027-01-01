//! Plurimath Native Extension
//!
//! The MRI tier of plurimath: it compiles the plurimath-rs crate with its
//! magnus bindings enabled. The engine defines `Plurimath::Native` (the
//! format facade's `abi_version`, `engine_version`, `request_json`) and
//! `Plurimath::Numeric::Native` (the numeric transport's `abi_version`,
//! `engine_version`, `evaluate_json`).

use magnus::{Error, Ruby};

/// Initialize the Plurimath native extension
///
/// This sets up `Plurimath::Native` and `Plurimath::Numeric::Native` with
/// the transport queries and the two JSON requests from plurimath-rs.
#[magnus::init]
fn init(ruby: &Ruby) -> Result<(), Error> {
    // The native surface is Ractor-callable: both transports are strings
    // in, JSON out, through the engine's own pure-Rust code. No Ruby
    // object is retained across a call.
    unsafe { rb_sys::rb_ext_ractor_safe(true) };

    plurimath::ruby::init(ruby)?;
    plurimath::numeric::ruby::init(ruby)
}
