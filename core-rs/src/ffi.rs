//! API C. Las cadenas se pasan como (puntero UTF‑8, longitud); no hace falta terminador.
#![allow(clippy::missing_safety_doc)]

use crate::calc;
use crate::fuzzy::{build_key, Index, Matcher, Query, TopK, NEG_INF};

unsafe fn str_from<'a>(p: *const u8, len: usize) -> &'a str {
    if p.is_null() || len == 0 {
        return "";
    }
    // Swift siempre entrega UTF‑8 válido; si no lo fuera, se reemplaza por vacío.
    std::str::from_utf8(std::slice::from_raw_parts(p, len)).unwrap_or("")
}

#[no_mangle]
pub extern "C" fn miyu_matcher_new() -> *mut Matcher {
    Box::into_raw(Box::new(Matcher::new()))
}

#[no_mangle]
pub unsafe extern "C" fn miyu_matcher_free(m: *mut Matcher) {
    if !m.is_null() {
        drop(Box::from_raw(m));
    }
}

#[no_mangle]
pub unsafe extern "C" fn miyu_query_new(p: *const u8, len: usize) -> *mut Query {
    Box::into_raw(Box::new(Query::new(str_from(p, len))))
}

#[no_mangle]
pub unsafe extern "C" fn miyu_query_free(q: *mut Query) {
    if !q.is_null() {
        drop(Box::from_raw(q));
    }
}

#[no_mangle]
pub unsafe extern "C" fn miyu_query_is_empty(q: *const Query) -> bool {
    (*q).is_empty()
}

#[no_mangle]
pub extern "C" fn miyu_index_new(keys_hint: usize, bytes_hint: usize) -> *mut Index {
    Box::into_raw(Box::new(Index::with_capacity(keys_hint, bytes_hint)))
}

#[no_mangle]
pub unsafe extern "C" fn miyu_index_free(i: *mut Index) {
    if !i.is_null() {
        drop(Box::from_raw(i));
    }
}

#[no_mangle]
pub unsafe extern "C" fn miyu_index_push(i: *mut Index, p: *const u8, len: usize, group: u32, penalty: f32) {
    (*i).push(str_from(p, len), group, penalty);
}

#[no_mangle]
pub unsafe extern "C" fn miyu_index_len(i: *const Index) -> usize {
    (*i).len()
}

/// Top‑K grupos por puntuación. Escribe hasta `k` resultados en `out_groups`/`out_scores`
/// (ordenados de mejor a peor) y su número en `*out_count`. Devuelve cuántos grupos coinciden.
#[no_mangle]
pub unsafe extern "C" fn miyu_index_search(
    i: *const Index, m: *mut Matcher, q: *const Query, k: usize,
    out_groups: *mut u32, out_scores: *mut f32, out_count: *mut usize,
) -> usize {
    let (top, hits) = (*i).search(&mut *m, &*q, k);
    for (n, (s, g)) in top.iter().enumerate() {
        *out_groups.add(n) = *g;
        *out_scores.add(n) = *s;
    }
    *out_count = top.len();
    hits
}

/// Todos los grupos que coinciden con su mejor puntuación (hasta `cap`). Devuelve el total.
#[no_mangle]
pub unsafe extern "C" fn miyu_index_matches(
    i: *const Index, m: *mut Matcher, q: *const Query,
    out_groups: *mut u32, out_scores: *mut f32, cap: usize,
) -> usize {
    let mut n = 0usize;
    (*i).for_each_match(&mut *m, &*q, |g, s| {
        if n < cap {
            *out_groups.add(n) = g;
            *out_scores.add(n) = s;
        }
        n += 1;
    });
    n
}

/// Puntuación de la consulta contra la clave `key` del índice (-inf si no coincide).
#[no_mangle]
pub unsafe extern "C" fn miyu_index_score(i: *const Index, m: *mut Matcher, q: *const Query, key: usize) -> f32 {
    let (h, b, mask) = (*i).key(key);
    (*m).score_raw(&*q, h, b, mask)
}

/// Posiciones (bytes) a resaltar de todos los tokens contra la clave `key`. Devuelve cuántas escribió.
#[no_mangle]
pub unsafe extern "C" fn miyu_index_positions(
    i: *const Index, m: *mut Matcher, q: *const Query, key: usize, out: *mut u32, cap: usize,
) -> usize {
    let (h, b, mask) = (*i).key(key);
    let m = &mut *m;
    if (*q).is_empty() || m.score_raw(&*q, h, b, mask) == NEG_INF {
        return 0;
    }
    let mut n = 0;
    for t in &(*q).tokens {
        for p in m.positions(t, h, b) {
            if n < cap {
                *out.add(n) = p as u32;
                n += 1;
            }
        }
    }
    n
}

/// Construye la clave al vuelo y puntúa (para nombres de archivo que no viven en un índice).
#[no_mangle]
pub unsafe extern "C" fn miyu_score_str(m: *mut Matcher, q: *const Query, p: *const u8, len: usize) -> f32 {
    let mut bytes = Vec::new();
    let mut bonus = Vec::new();
    let mask = build_key(str_from(p, len), &mut bytes, &mut bonus);
    (*m).score_raw(&*q, &bytes, &bonus, mask)
}

/// Escanea `n` claves (índices [start, start+n)) y devuelve el Top‑K por clave sin agrupar.
/// Útil para medir el bucle puro sin la lógica de grupos.
#[no_mangle]
pub unsafe extern "C" fn miyu_index_topk_keys(
    i: *const Index, m: *mut Matcher, q: *const Query, k: usize, out_keys: *mut u32, out_count: *mut usize,
) -> usize {
    let idx = &*i;
    let m = &mut *m;
    let q = &*q;
    let mut top = TopK::new(k);
    let mut hits = 0;
    for key in 0..idx.len() {
        if !idx.mask_matches(q, key) {
            continue;
        }
        let (h, b, mask) = idx.key(key);
        let s = m.score_raw(q, h, b, mask);
        if s > NEG_INF {
            hits += 1;
            top.add(s, key as u32);
        }
    }
    for (n, (_, key)) in top.items.iter().enumerate() {
        *out_keys.add(n) = *key;
    }
    *out_count = top.items.len();
    hits
}

#[no_mangle]
pub unsafe extern "C" fn miyu_calc_eval(p: *const u8, len: usize, out: *mut f64) -> bool {
    match calc::evaluate(str_from(p, len)) {
        Some(v) => {
            *out = v;
            true
        }
        None => false,
    }
}

/// Formatea como la calculadora de Swift. Devuelve la longitud (escribe hasta `cap` bytes).
#[no_mangle]
pub unsafe extern "C" fn miyu_calc_format(v: f64, out: *mut u8, cap: usize) -> usize {
    let s = calc::format(v);
    let n = s.len().min(cap);
    std::ptr::copy_nonoverlapping(s.as_ptr(), out, n);
    s.len()
}
