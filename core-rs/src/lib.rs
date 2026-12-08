//! Núcleo de MiyuCast en Rust: búsqueda difusa (fzy), Top‑K y calculadora.
//! `ffi` expone una API C (ver `include/miyu_core.h`) para llamarlo desde Swift.

pub mod calc;
pub mod ffi;
pub mod fuzzy;

pub use fuzzy::{fold, Index, Matcher, Query, SearchKey, TopK, NEG_INF};
