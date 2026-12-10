//! Port 1:1 de `Fuzzy.swift`: puntuación difusa de fzy (Smith‑Waterman con huecos afines
//! y bonus por inicio de palabra), rechazo por bitmask de 64 bits y escaneo de subsecuencia.
//! Las constantes y el orden de las operaciones son los mismos que en Swift para que las
//! puntuaciones salgan idénticas y la comparación de velocidad sea justa.

use std::borrow::Cow;
use unicode_normalization::char::is_combining_mark;
use unicode_normalization::UnicodeNormalization;

pub const MAX_LEN: usize = 128;
pub const MAX_NEEDLE: usize = 32;
pub const NEG_INF: f32 = f32::NEG_INFINITY;

const GAP_LEADING: f32 = -0.005;
const GAP_TRAILING: f32 = -0.005;
const GAP_INNER: f32 = -0.01;
const CONSECUTIVE: f32 = 1.0;
const PREFIX_BONUS: f32 = 1.0;
const EXACT_BONUS: f32 = 3.0;

#[inline(always)]
fn lower(c: u8) -> u8 {
    if c.is_ascii_uppercase() { c + 32 } else { c }
}

#[inline(always)]
fn is_word(c: u8) -> bool {
    c.is_ascii_alphanumeric() || c >= 0x80
}

#[inline(always)]
pub fn bit(c: u8) -> u64 {
    match c {
        b'a'..=b'z' => 1 << (c - b'a'),
        b'0'..=b'9' => 1 << (c - b'0' + 26),
        _ => 1 << (36 + (c as u64) % 28),
    }
}

#[inline(always)]
fn bonus(last: u8, ch: u8) -> f32 {
    if !is_word(ch) { return 0.0; }
    if last == b'/' || last == b'\\' { return 0.9; }
    if last == b'.' { return 0.6; }
    if !is_word(last) { return 0.8; }
    if ch.is_ascii_uppercase() && last.is_ascii_lowercase() { return 0.7; }
    if ch.is_ascii_digit() && !last.is_ascii_digit() { return 0.4; }
    0.0
}

/// Plegado de acentos y ancho para que "musica" encuentre "Música".
/// Atajo: el texto ASCII (casi todo) se devuelve sin copiar.
pub fn fold(s: &str) -> Cow<'_, str> {
    if s.is_ascii() {
        return Cow::Borrowed(s);
    }
    let stripped: String = s.nfd().filter(|c| !is_combining_mark(*c)).nfc().map(|c| match c as u32 {
        0xFF01..=0xFF5E => char::from_u32(c as u32 - 0xFEE0).unwrap_or(c), // ancho completo → ASCII
        0x3000 => ' ',
        _ => c,
    }).collect();
    Cow::Owned(stripped)
}

/// Escribe en `out` la clave de búsqueda de `s` (bytes en minúscula + bonus) y devuelve la máscara.
#[inline]
pub fn build_key(s: &str, bytes: &mut Vec<u8>, bonuses: &mut Vec<f32>) -> u64 {
    let folded = fold(s);
    let orig = folded.as_bytes();
    let orig = &orig[..orig.len().min(MAX_LEN)];
    let mut last = b'/';
    let mut mask = 0u64;
    bytes.reserve(orig.len());
    bonuses.reserve(orig.len());
    for &c in orig {
        bonuses.push(bonus(last, c));
        let l = lower(c);
        bytes.push(l);
        mask |= bit(l);
        last = c;
    }
    mask
}

/// Clave precomputada e inmutable de una cadena (equivale a `SearchKey` de Swift).
#[derive(Clone, Debug)]
pub struct SearchKey {
    pub bytes: Vec<u8>,
    pub bonus: Vec<f32>,
    pub mask: u64,
}

impl SearchKey {
    pub fn new(s: &str) -> Self {
        let mut bytes = Vec::new();
        let mut bonus = Vec::new();
        let mask = build_key(s, &mut bytes, &mut bonus);
        SearchKey { bytes, bonus, mask }
    }
}

fn is_hspace(c: char) -> bool {
    // CharacterSet.whitespaces de Foundation: espacios horizontales (Zs) + tabulador.
    c == '\t' || (c.is_whitespace() && !matches!(c, '\n' | '\r' | '\x0b' | '\x0c' | '\u{85}' | '\u{2028}' | '\u{2029}'))
}

/// Consulta analizada: los tokens separados por espacio deben coincidir todos (como fzf).
#[derive(Clone, Debug, Default)]
pub struct Query {
    pub normalized: String,
    pub tokens: Vec<Vec<u8>>,
    pub masks: Vec<u64>,
}

impl Query {
    pub fn new(s: &str) -> Self {
        let folded = fold(s).to_lowercase();
        let normalized = folded.trim_matches(is_hspace).to_string();
        let mut tokens = Vec::new();
        let mut masks = Vec::new();
        for part in normalized.split(' ').filter(|p| !p.is_empty()).take(6) {
            let b = part.as_bytes();
            let t = b[..b.len().min(MAX_NEEDLE)].to_vec();
            masks.push(t.iter().fold(0u64, |m, &c| m | bit(c)));
            tokens.push(t);
        }
        Query { normalized, tokens, masks }
    }

    #[inline(always)]
    pub fn is_empty(&self) -> bool {
        self.tokens.is_empty()
    }
}

/// No es thread-safe: tiene buffers de trabajo. Uno por hilo.
pub struct Matcher {
    buf: Box<[f32; 4 * MAX_LEN]>,
}

impl Default for Matcher {
    fn default() -> Self {
        Self::new()
    }
}

impl Matcher {
    pub fn new() -> Self {
        Matcher { buf: Box::new([0.0; 4 * MAX_LEN]) }
    }

    /// Puntuación de toda la consulta contra una clave, o -inf si no coincide.
    #[inline(always)]
    pub fn score_raw(&mut self, q: &Query, hay: &[u8], bonus: &[f32], mask: u64) -> f32 {
        for &m in &q.masks {
            if m & mask != m {
                return NEG_INF;
            }
        }
        let mut total = 0.0f32;
        for t in &q.tokens {
            let s = self.score_token(t, hay, bonus);
            if s == NEG_INF {
                return NEG_INF;
            }
            total += s;
        }
        total
    }

    #[inline(always)]
    pub fn score(&mut self, q: &Query, key: &SearchKey) -> f32 {
        self.score_raw(q, &key.bytes, &key.bonus, key.mask)
    }

    pub fn score_token(&mut self, needle: &[u8], hay: &[u8], bonus: &[f32]) -> f32 {
        let n = needle.len();
        let m = hay.len();
        if n == 0 {
            return 0.0;
        }
        if n > m {
            return NEG_INF;
        }

        // Rechazo rápido por subsecuencia.
        let mut k = 0;
        for &h in hay {
            if h == needle[k] {
                k += 1;
                if k == n {
                    break;
                }
            }
        }
        if k < n {
            return NEG_INF;
        }

        let mut extra = 0.0f32;
        if hay[..n] == *needle {
            extra += PREFIX_BONUS;
            if n == m {
                extra += EXACT_BONUS;
            }
        }

        // Bucle caliente sin comprobaciones de límites (equivale a -Ounchecked en Swift):
        // n ≤ m ≤ MAX_LEN y j-1 solo se lee cuando j > 0.
        debug_assert!(m <= MAX_LEN && bonus.len() >= m);
        let base = self.buf.as_mut_ptr();
        let (mut pd, mut pm, mut cd, mut cm) =
            unsafe { (base, base.add(MAX_LEN), base.add(2 * MAX_LEN), base.add(3 * MAX_LEN)) };
        let hp = hay.as_ptr();
        let bp = bonus.as_ptr();
        for (i, &nc) in needle.iter().enumerate() {
            let mut prev = NEG_INF;
            let gap = if i == n - 1 { GAP_TRAILING } else { GAP_INNER };
            unsafe {
                for j in 0..m {
                    if *hp.add(j) == nc {
                        let s = if i == 0 {
                            j as f32 * GAP_LEADING + *bp.add(j)
                        } else if j > 0 {
                            (*pm.add(j - 1) + *bp.add(j)).max(*pd.add(j - 1) + CONSECUTIVE)
                        } else {
                            NEG_INF
                        };
                        *cd.add(j) = s;
                        prev = s.max(prev + gap);
                    } else {
                        *cd.add(j) = NEG_INF;
                        prev += gap;
                    }
                    *cm.add(j) = prev;
                }
            }
            std::mem::swap(&mut pd, &mut cd);
            std::mem::swap(&mut pm, &mut cm);
        }
        unsafe { *pm.add(m - 1) + extra }
    }

    /// Posiciones (bytes) del mejor alineamiento; solo para resaltar las filas visibles.
    pub fn positions(&mut self, needle: &[u8], hay: &[u8], bonus: &[f32]) -> Vec<usize> {
        let n = needle.len();
        let m = hay.len();
        if n == 0 || n > m || self.score_token(needle, hay, bonus) == NEG_INF {
            return Vec::new();
        }
        let mut dd = vec![NEG_INF; n * m];
        let mut mm = vec![NEG_INF; n * m];
        for i in 0..n {
            let mut prev = NEG_INF;
            let gap = if i == n - 1 { GAP_TRAILING } else { GAP_INNER };
            for j in 0..m {
                if hay[j] == needle[i] {
                    let s = if i == 0 {
                        j as f32 * GAP_LEADING + bonus[j]
                    } else if j > 0 {
                        (mm[(i - 1) * m + j - 1] + bonus[j]).max(dd[(i - 1) * m + j - 1] + CONSECUTIVE)
                    } else {
                        NEG_INF
                    };
                    dd[i * m + j] = s;
                    prev = s.max(prev + gap);
                } else {
                    prev += gap;
                }
                mm[i * m + j] = prev;
            }
        }
        let mut pos = vec![0usize; n];
        let mut match_required = false;
        let mut j = m as isize - 1;
        let mut i = n as isize - 1;
        while i >= 0 {
            let iu = i as usize;
            while j >= 0 {
                let ju = j as usize;
                let d = dd[iu * m + ju];
                if d != NEG_INF && (match_required || d == mm[iu * m + ju]) {
                    match_required = iu > 0 && ju > 0 && d == dd[(iu - 1) * m + ju - 1] + CONSECUTIVE;
                    pos[iu] = ju;
                    j -= 1;
                    break;
                }
                j -= 1;
            }
            i -= 1;
        }
        pos
    }
}

/// Mantiene los K mejores sin ordenar todo (inserción binaria), igual que `TopK` de Swift.
pub struct TopK<T> {
    k: usize,
    pub items: Vec<(f32, T)>,
}

impl<T> TopK<T> {
    pub fn new(k: usize) -> Self {
        TopK { k, items: Vec::with_capacity(k + 1) }
    }

    #[inline(always)]
    pub fn add(&mut self, score: f32, value: T) {
        if self.items.len() == self.k {
            match self.items.last() {
                Some(last) if score <= last.0 => return,
                None => return, // k == 0
                _ => {}
            }
        }
        let (mut lo, mut hi) = (0, self.items.len());
        while lo < hi {
            let mid = (lo + hi) >> 1;
            if self.items[mid].0 >= score { lo = mid + 1 } else { hi = mid }
        }
        self.items.insert(lo, (score, value));
        if self.items.len() > self.k {
            self.items.pop();
        }
    }
}

/// Índice de claves en estructura de arrays (SoA): todos los bytes, bonus y máscaras
/// contiguos en memoria. El filtro por máscara recorre un `Vec<u64>` denso.
/// Cada clave pertenece a un grupo (un elemento con alias); claves del mismo grupo
/// deben añadirse seguidas. `penalty` se resta (alias = 0.15, como en Swift).
#[derive(Default)]
pub struct Index {
    bytes: Vec<u8>,
    bonus: Vec<f32>,
    offs: Vec<u32>,
    masks: Vec<u64>,
    groups: Vec<u32>,
    penalty: Vec<f32>,
}

impl Index {
    pub fn new() -> Self {
        Index { offs: vec![0], ..Default::default() }
    }

    pub fn with_capacity(keys: usize, bytes: usize) -> Self {
        let mut offs = Vec::with_capacity(keys + 1);
        offs.push(0);
        Index {
            bytes: Vec::with_capacity(bytes),
            bonus: Vec::with_capacity(bytes),
            offs,
            masks: Vec::with_capacity(keys),
            groups: Vec::with_capacity(keys),
            penalty: Vec::with_capacity(keys),
        }
    }

    pub fn len(&self) -> usize {
        self.masks.len()
    }

    pub fn is_empty(&self) -> bool {
        self.masks.is_empty()
    }

    pub fn push(&mut self, s: &str, group: u32, penalty: f32) {
        let mask = build_key(s, &mut self.bytes, &mut self.bonus);
        self.offs.push(self.bytes.len() as u32);
        self.masks.push(mask);
        self.groups.push(group);
        self.penalty.push(penalty);
    }

    #[inline(always)]
    pub fn key(&self, i: usize) -> (&[u8], &[f32], u64) {
        let (a, b) = (self.offs[i] as usize, self.offs[i + 1] as usize);
        (&self.bytes[a..b], &self.bonus[a..b], self.masks[i])
    }

    /// Filtro por máscara: lee solo el `Vec<u64>` denso.
    #[inline(always)]
    pub fn mask_matches(&self, q: &Query, i: usize) -> bool {
        let mask = self.masks[i];
        q.masks.iter().all(|&qm| qm & mask == qm)
    }

    pub fn group(&self, i: usize) -> u32 {
        self.groups[i]
    }

    /// Recorre todas las claves y llama a `f(grupo, mejor_puntuación)` por cada grupo que coincide.
    #[inline(always)]
    pub fn for_each_match(&self, m: &mut Matcher, q: &Query, mut f: impl FnMut(u32, f32)) {
        let mut cur_group = u32::MAX;
        let mut best = NEG_INF;
        for i in 0..self.masks.len() {
            let g = self.groups[i];
            if g != cur_group {
                if best != NEG_INF {
                    f(cur_group, best);
                }
                cur_group = g;
                best = NEG_INF;
            }
            let mask = self.masks[i];
            // Filtro barato antes de tocar bytes: el mismo AND que hace Swift.
            if q.masks.iter().any(|&qm| qm & mask != qm) {
                continue;
            }
            let (hay, bonus, _) = self.key(i);
            let mut s = m.score_raw(q, hay, bonus, mask);
            if s == NEG_INF {
                continue;
            }
            s -= self.penalty[i];
            if s > best {
                best = s;
            }
        }
        if best != NEG_INF {
            f(cur_group, best);
        }
    }

    /// Top‑K grupos. Devuelve el número total de grupos que coinciden.
    pub fn search(&self, m: &mut Matcher, q: &Query, k: usize) -> (Vec<(f32, u32)>, usize) {
        let mut top = TopK::new(k);
        let mut hits = 0;
        self.for_each_match(m, q, |g, s| {
            hits += 1;
            top.add(s, g);
        });
        (top.items, hits)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn positions_follow_consecutive_chain() {
        let mut m = Matcher::new();
        let key = SearchKey::new("ab_abcd");
        assert_eq!(m.positions(b"abcd", &key.bytes, &key.bonus), vec![3, 4, 5, 6]);
    }
}
