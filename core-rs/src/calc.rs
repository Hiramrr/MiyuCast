//! Port 1:1 de `Calculator.swift`: descenso recursivo que solo responde cuando la entrada
//! es realmente matemática (tiene un operador binario o una función).

pub fn evaluate(input: &str) -> Option<f64> {
    let mut s = input
        .to_lowercase()
        .replace('×', "*")
        .replace('÷', "/")
        .replace("**", "^")
        .replace(' ', "");
    if s.starts_with('=') {
        s.remove(0);
    }
    s = if !s.contains('.') { s.replace(',', ".") } else { s.replace(',', "") };
    if s.is_empty() || s.chars().count() >= 200 {
        return None;
    }
    let mut p = Parser { c: s.as_bytes(), i: 0, is_math: false };
    let v = p.expr()?;
    if p.i == p.c.len() && p.is_math && v.is_finite() { Some(v) } else { None }
}

/// Igual que `String(format: "%.10g")` + quitar ceros, o entero si es exacto.
pub fn format(v: f64) -> String {
    if v == v.round() && v.abs() < 1e15 {
        return (v as i64).to_string();
    }
    format_g10(v)
}

fn format_g10(v: f64) -> String {
    const P: i32 = 10;
    if v.is_nan() {
        return "nan".into();
    }
    if v.is_infinite() {
        return if v > 0.0 { "inf".into() } else { "-inf".into() };
    }
    // El exponente tras redondear a P cifras significativas decide el estilo (regla de %g).
    let e_repr = format!("{:.*e}", (P - 1) as usize, v);
    let (mant, exp) = e_repr.split_once('e').unwrap();
    let x: i32 = exp.parse().unwrap();
    if x < -4 || x >= P {
        let mant = strip_zeros(mant);
        let sign = if x < 0 { '-' } else { '+' };
        format!("{}e{}{:02}", mant, sign, x.abs())
    } else {
        strip_zeros(&format!("{:.*}", (P - 1 - x) as usize, v)).to_string()
    }
}

fn strip_zeros(s: &str) -> &str {
    if s.contains('.') { s.trim_end_matches('0').trim_end_matches('.') } else { s }
}

struct Parser<'a> {
    c: &'a [u8],
    i: usize,
    is_math: bool,
}

#[inline(always)]
fn is_letter(x: Option<u8>) -> bool {
    matches!(x, Some(b'a'..=b'z'))
}

impl Parser<'_> {
    #[inline(always)]
    fn peek(&self) -> Option<u8> {
        self.c.get(self.i).copied()
    }

    fn expr(&mut self) -> Option<f64> {
        let mut v = self.term()?;
        while let Some(ch @ (b'+' | b'-')) = self.peek() {
            self.i += 1;
            self.is_math = true;
            let r = self.term()?;
            v = if ch == b'+' { v + r } else { v - r };
        }
        Some(v)
    }

    fn term(&mut self) -> Option<f64> {
        let mut v = self.power()?;
        while let Some(ch) = self.peek() {
            if ch == b'*' || ch == b'/' || ch == b'%' || (ch == b'x' && !is_letter(self.c.get(self.i + 1).copied())) {
                self.i += 1;
                self.is_math = true;
                let r = self.power()?;
                match ch {
                    b'/' => v /= r,
                    b'%' => v %= r, // truncatingRemainder
                    _ => v *= r,
                }
            } else if ch == b'(' || is_letter(Some(ch)) {
                // multiplicación implícita: 2(3), 2pi
                let r = self.power()?;
                v *= r;
                self.is_math = true;
            } else {
                break;
            }
        }
        Some(v)
    }

    fn power(&mut self) -> Option<f64> {
        let b = self.unary()?;
        if self.peek() == Some(b'^') {
            self.i += 1;
            self.is_math = true;
            let e = self.power()?;
            return Some(b.powf(e));
        }
        Some(b)
    }

    fn unary(&mut self) -> Option<f64> {
        if self.peek() == Some(b'-') {
            self.i += 1;
            return self.unary().map(|v| -v);
        }
        if self.peek() == Some(b'+') {
            self.i += 1;
            return self.unary();
        }
        let mut v = self.primary()?;
        if self.peek() == Some(b'!') {
            self.i += 1;
            self.is_math = true;
            if !(0.0..=170.0).contains(&v) || v != v.round() {
                return None;
            }
            v = (1..=(v as i64).max(1)).fold(1.0, |acc, k| acc * k as f64);
        }
        Some(v)
    }

    fn primary(&mut self) -> Option<f64> {
        let ch = self.peek()?;
        if ch == b'(' {
            self.i += 1;
            let v = self.expr()?;
            if self.peek() != Some(b')') {
                return None;
            }
            self.i += 1;
            return Some(v);
        }
        if ch.is_ascii_digit() || ch == b'.' {
            let start = self.i;
            while matches!(self.peek(), Some(b'0'..=b'9' | b'.')) {
                self.i += 1;
            }
            // Solo dígitos y puntos: es UTF‑8 válido.
            return std::str::from_utf8(&self.c[start..self.i]).ok()?.parse().ok();
        }
        if is_letter(Some(ch)) {
            let start = self.i;
            while is_letter(self.peek()) {
                self.i += 1;
            }
            let f: fn(f64) -> f64 = match &self.c[start..self.i] {
                b"pi" => return Some(std::f64::consts::PI),
                b"e" => return Some(std::f64::consts::E),
                b"sqrt" | b"raiz" => f64::sqrt,
                b"abs" => f64::abs,
                b"sin" | b"sen" => f64::sin,
                b"cos" => f64::cos,
                b"tan" => f64::tan,
                b"ln" => f64::ln,
                b"log" => f64::log10,
                b"exp" => f64::exp,
                b"round" => f64::round,
                b"floor" => f64::floor,
                b"ceil" => f64::ceil,
                _ => return None,
            };
            if self.peek() != Some(b'(') {
                return None;
            }
            self.i += 1;
            let a = self.expr()?;
            if self.peek() != Some(b')') {
                return None;
            }
            self.i += 1;
            self.is_math = true;
            return Some(f(a));
        }
        None
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ev(s: &str) -> Option<String> {
        evaluate(s).map(format)
    }

    #[test]
    fn basics() {
        assert_eq!(ev("12*(3+4)/2").as_deref(), Some("42"));
        assert_eq!(ev("2^10").as_deref(), Some("1024"));
        assert_eq!(ev("5!").as_deref(), Some("120"));
        assert_eq!(ev("sqrt(2)").as_deref(), Some("1.414213562"));
        assert_eq!(ev("2pi").as_deref(), Some("6.283185307"));
        assert_eq!(ev("3x4").as_deref(), Some("12"));
        assert_eq!(ev("1,5*2").as_deref(), Some("3"));
        assert_eq!(ev("2048"), None);
        assert_eq!(ev("hola"), None);
        assert_eq!(ev("1/0"), None);
        assert_eq!(ev("10^20").as_deref(), Some("1e+20"));
        assert_eq!(ev("1/3").as_deref(), Some("0.3333333333"));
        assert_eq!(ev("0.00001*1.5").as_deref(), Some("1.5e-05"));
    }
}
