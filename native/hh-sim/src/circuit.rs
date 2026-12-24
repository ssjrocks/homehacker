//! Analog circuit solver: nodal analysis with implicit Euler for capacitors and Newton iteration
//! for the nonlinear parts. Every voltage source has a series resistance, as real ones do, so the
//! whole circuit is conductances and current sources.

pub type Node = usize;
pub type ElemId = usize;

/// Node 0 is the solver's own reference. Every other node leaks to it very slightly, so circuits
/// that share no ground still have a solution.
const GMIN: f64 = 1e-9;
const VT: f64 = 0.02585;

#[derive(Clone, Debug)]
pub enum Elem {
    Resistor { a: Node, b: Node, ohms: f64 },
    /// An ideal source of `volts` behind `ohms`.
    Source { p: Node, n: Node, volts: f64, ohms: f64 },
    /// A bench supply: holds `volts` until that takes more than `amps`, then holds the current.
    Supply { p: Node, n: Node, volts: f64, amps: f64, mode: Mode },
    Capacitor { a: Node, b: Node, farads: f64, v: f64 },
    /// Diode or LED: saturation current, emission coefficient and series resistance.
    Diode { a: Node, k: Node, is: f64, n: f64, rs: f64 },
    /// A part that draws `amps` between two nodes. Below a volt or so it can't any more.
    Current { from: Node, to: Node, amps: f64 },
    /// N-channel MOSFET as a gate-controlled resistor, plus its body diode's blocking ignored.
    Nmos { d: Node, g: Node, s: Node, vth: f64, ron: f64 },
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub enum Mode {
    /// Something else holds it up, or it is switched off.
    #[default]
    Idle,
    Volts,
    Amps,
}

const SUPPLY_OHMS: f64 = 0.02;

#[derive(Default, Clone)]
pub struct Circuit {
    nodes: usize,
    elems: Vec<Elem>,
    v: Vec<f64>,
    a: Vec<f64>,
    rhs: Vec<f64>,
    dirty: bool,
    has_cap: bool,
    /// False when the last solve hit its iteration limit.
    pub converged: bool,
}

/// Current and slope of a diode behind its series resistance, at `v` across the pair.
fn diode(v: f64, is: f64, n: f64, rs: f64) -> (f64, f64) {
    let nvt = n * VT;
    if v <= 0.0 {
        let e = (v / nvt).exp();
        return (is * (e - 1.0), (is * e / nvt).max(1e-12));
    }
    // Solve j + rs*i(j) = v for the junction voltage j. The start is above the root, and the
    // function is convex there, so Newton walks down to it.
    let mut j = v.min(nvt * (v / (rs * is) + 1.0).ln());
    for _ in 0..40 {
        let e = (j / nvt).exp();
        let f = j + rs * is * (e - 1.0) - v;
        let d = f / (1.0 + rs * is * e / nvt);
        j -= d;
        if d.abs() < 1e-10 {
            break;
        }
    }
    let e = (j / nvt).exp();
    let gj = is * e / nvt;
    (is * (e - 1.0), (gj / (1.0 + gj * rs)).max(1e-12))
}

impl Circuit {
    pub fn new() -> Self {
        Self { nodes: 1, v: vec![0.0], dirty: true, converged: true, ..Default::default() }
    }

    pub fn node(&mut self) -> Node {
        self.nodes += 1;
        self.v.push(0.0);
        self.nodes - 1
    }

    pub fn add(&mut self, e: Elem) -> ElemId {
        self.has_cap |= matches!(e, Elem::Capacitor { .. });
        self.elems.push(e);
        self.dirty = true;
        self.elems.len() - 1
    }

    pub fn v(&self, n: Node) -> f64 {
        self.v[n]
    }

    pub fn set_source(&mut self, id: ElemId, new_v: f64, new_r: f64) {
        if let Elem::Source { volts, ohms, .. } = &mut self.elems[id]
            && (*volts != new_v || *ohms != new_r)
        {
            *volts = new_v;
            *ohms = new_r;
            self.dirty = true;
        }
    }

    pub fn set_supply(&mut self, id: ElemId, new_v: f64, new_i: f64) {
        if let Elem::Supply { volts, amps, mode, .. } = &mut self.elems[id]
            && (*volts != new_v || *amps != new_i)
        {
            (*volts, *amps) = (new_v, new_i);
            *mode = if new_i > 0.0 { Mode::Volts } else { Mode::Idle };
            self.dirty = true;
        }
    }

    /// Whether a bench supply is at its limit.
    pub fn limiting(&self, id: ElemId) -> bool {
        matches!(self.elems[id], Elem::Supply { mode: Mode::Amps, .. })
    }

    pub fn has_cap(&self) -> bool {
        self.has_cap
    }

    pub fn set_ohms(&mut self, id: ElemId, r: f64) {
        if let Elem::Resistor { ohms, .. } = &mut self.elems[id]
            && *ohms != r
        {
            *ohms = r;
            self.dirty = true;
        }
    }

    pub fn set_amps(&mut self, id: ElemId, i: f64) {
        if let Elem::Current { amps, .. } = &mut self.elems[id]
            && *amps != i
        {
            *amps = i;
            self.dirty = true;
        }
    }

    /// Current through an element: a to b, anode to cathode, drain to source, and for a source the
    /// current it delivers out of its positive end.
    pub fn current(&self, id: ElemId) -> f64 {
        match self.elems[id] {
            Elem::Resistor { a, b, ohms } => (self.v[a] - self.v[b]) / ohms,
            Elem::Source { p, n, volts, ohms } => (volts - (self.v[p] - self.v[n])) / ohms,
            Elem::Supply { p, n, volts, amps, mode } => match mode {
                Mode::Idle => 0.0,
                Mode::Volts => (volts - (self.v[p] - self.v[n])) / SUPPLY_OHMS,
                Mode::Amps => amps,
            },
            Elem::Capacitor { .. } => 0.0,
            Elem::Diode { a, k, is, n, rs } => diode(self.v[a] - self.v[k], is, n, rs).0,
            Elem::Current { from, to, amps } => draw(self.v[from] - self.v[to], amps).0,
            Elem::Nmos { d, g, s, vth, ron } => {
                (self.v[d] - self.v[s]) * nmos_g(self.v[g] - self.v[s], vth, ron)
            }
        }
    }

    /// Finds the node voltages after `dt` seconds with the present sources.
    pub fn solve(&mut self, dt: f64) {
        if !self.dirty && !self.has_cap {
            return;
        }
        self.dirty = false;
        let m = self.nodes - 1;
        if m == 0 {
            return;
        }
        let nonlinear =
            self.elems.iter().any(|e| matches!(e, Elem::Diode { .. } | Elem::Nmos { .. } | Elem::Supply { .. } | Elem::Current { .. }));
        self.converged = !nonlinear;
        for iter in 0..80 {
            self.stamp(m, dt);
            self.eliminate(m);
            // Settled when the voltages across the nonlinear parts stop moving. The circuit as a
            // whole may still drift against the reference by rounding, which means nothing.
            let step = |n: Node| if n == 0 { 0.0 } else { self.rhs[n - 1] - self.v[n] };
            let worst = self.elems.iter().fold(0.0f64, |w, e| match *e {
                Elem::Diode { a, k, .. } | Elem::Current { from: a, to: k, .. } => w.max((step(a) - step(k)).abs()),
                Elem::Nmos { d, g, s, .. } => {
                    w.max((step(g) - step(s)).abs()).max((step(d) - step(s)).abs())
                }
                _ => w,
            });
            for i in 0..m {
                let d = self.rhs[i] - self.v[i + 1];
                // Late iterations are damped, for the rare circuit that would oscillate.
                self.v[i + 1] += if iter < 25 { d } else { d * 0.4 };
            }
            let mut switched = false;
            for e in &mut self.elems {
                if let Elem::Supply { p, n, volts, amps, mode } = e
                    && *amps > 0.0
                {
                    let over = self.v[*p] - self.v[*n] - *volts;
                    let next = match *mode {
                        Mode::Volts if -over / SUPPLY_OHMS > *amps => Mode::Amps,
                        Mode::Volts if over > 1e-9 => Mode::Idle,
                        Mode::Amps if over > 0.0 => Mode::Volts,
                        Mode::Idle if over < 0.0 => Mode::Volts,
                        same => same,
                    };
                    switched |= next != *mode;
                    *mode = next;
                }
            }
            if !nonlinear || worst < 1e-6 && !switched {
                self.converged = true;
                break;
            }
        }
        for e in &mut self.elems {
            if let Elem::Capacitor { a, b, v, .. } = e {
                *v = self.v[*a] - self.v[*b];
            }
        }
    }

    fn stamp(&mut self, m: usize, dt: f64) {
        self.a.clear();
        self.a.resize(m * m, 0.0);
        self.rhs.clear();
        self.rhs.resize(m, 0.0);
        for i in 0..m {
            self.a[i * m + i] = GMIN;
        }
        let (a, rhs, v) = (&mut self.a, &mut self.rhs, &self.v);
        let mut g = |p: Node, q: Node, g: f64, i_into_p: f64| {
            if p > 0 {
                a[(p - 1) * m + p - 1] += g;
                rhs[p - 1] += i_into_p;
            }
            if q > 0 {
                a[(q - 1) * m + q - 1] += g;
                rhs[q - 1] -= i_into_p;
            }
            if p > 0 && q > 0 {
                a[(p - 1) * m + q - 1] -= g;
                a[(q - 1) * m + p - 1] -= g;
            }
        };
        for e in &self.elems {
            match *e {
                Elem::Resistor { a, b, ohms } => g(a, b, 1.0 / ohms, 0.0),
                Elem::Source { p, n, volts, ohms } => g(p, n, 1.0 / ohms, volts / ohms),
                Elem::Supply { p, n, volts, amps, mode } => match mode {
                    Mode::Idle => {}
                    Mode::Volts => g(p, n, 1.0 / SUPPLY_OHMS, volts / SUPPLY_OHMS),
                    Mode::Amps => g(p, n, 0.0, amps),
                },
                Elem::Capacitor { a, b, farads, v } => {
                    let c = farads / dt;
                    g(a, b, c, c * v);
                }
                Elem::Diode { a, k, is, n, rs } => {
                    let vd = v[a] - v[k];
                    let (i, gd) = diode(vd, is, n, rs);
                    g(a, k, gd, gd * vd - i);
                }
                Elem::Current { from, to, amps } => {
                    let vd = v[from] - v[to];
                    let (i, gd) = draw(vd, amps);
                    g(from, to, gd, gd * vd - i);
                }
                Elem::Nmos { d, g: gate, s, vth, ron } => {
                    g(d, s, nmos_g(v[gate] - v[s], vth, ron), 0.0)
                }
            }
        }
    }

    /// Gaussian elimination with partial pivoting; leaves the solution in `rhs`.
    fn eliminate(&mut self, m: usize) {
        let (a, b) = (&mut self.a, &mut self.rhs);
        for c in 0..m {
            let mut p = c;
            for r in c + 1..m {
                if a[r * m + c].abs() > a[p * m + c].abs() {
                    p = r;
                }
            }
            if p != c {
                for k in c..m {
                    a.swap(c * m + k, p * m + k);
                }
                b.swap(c, p);
            }
            let d = a[c * m + c];
            for r in c + 1..m {
                let f = a[r * m + c] / d;
                if f != 0.0 {
                    let (top, bottom) = a.split_at_mut(r * m);
                    let pivot = &top[c * m + c..c * m + m];
                    for (x, y) in bottom[c..m].iter_mut().zip(pivot) {
                        *x -= f * y;
                    }
                    b[r] -= f * b[c];
                }
            }
        }
        for c in (0..m).rev() {
            let mut s = b[c];
            for k in c + 1..m {
                s -= a[c * m + k] * b[k];
            }
            b[c] = s / a[c * m + c];
        }
    }
}

/// What a part that wants `amps` gets at `v` volts, and the slope of that.
fn draw(v: f64, amps: f64) -> (f64, f64) {
    const FULL: f64 = 1.0;
    if v >= FULL { (amps, 0.0) } else { (amps * v / FULL, amps / FULL) }
}

fn nmos_g(vgs: f64, vth: f64, ron: f64) -> f64 {
    // Fully on about 1 V above threshold, smooth in between so Newton settles.
    let x = ((vgs - vth) / 1.0).clamp(0.0, 1.0);
    1e-9 + x * x * (3.0 - 2.0 * x) / ron
}

/// Saturation current that gives an LED `vf` volts at 20 mA.
pub fn led_is(vf: f64, n: f64, rs: f64) -> f64 {
    0.02 / (((vf - 0.02 * rs) / (n * VT)).exp() - 1.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn near(a: f64, b: f64, tol: f64) {
        assert!((a - b).abs() <= tol, "{a} is not within {tol} of {b}");
    }

    #[test]
    fn divider() {
        let mut c = Circuit::new();
        let (vcc, mid, gnd) = (c.node(), c.node(), c.node());
        c.add(Elem::Source { p: vcc, n: gnd, volts: 5.0, ohms: 0.001 });
        c.add(Elem::Resistor { a: vcc, b: mid, ohms: 10_000.0 });
        c.add(Elem::Resistor { a: mid, b: gnd, ohms: 20_000.0 });
        c.solve(1e-3);
        near(c.v(mid) - c.v(gnd), 3.3333, 1e-3);
    }

    #[test]
    fn led_with_resistor() {
        // Red LED, 2.0 V at 20 mA, 220 ohm from 5 V: (5 - ~1.95) / 220 is about 13.9 mA.
        let mut c = Circuit::new();
        let (vcc, a, gnd) = (c.node(), c.node(), c.node());
        c.add(Elem::Source { p: vcc, n: gnd, volts: 5.0, ohms: 0.01 });
        c.add(Elem::Resistor { a: vcc, b: a, ohms: 220.0 });
        let led = c.add(Elem::Diode { a, k: gnd, is: led_is(2.0, 2.0, 5.0), n: 2.0, rs: 5.0 });
        c.solve(1e-3);
        assert!(c.converged);
        near(c.current(led), 0.0139, 0.0003);
    }

    #[test]
    fn led_backwards_blocks() {
        let mut c = Circuit::new();
        let (vcc, a, gnd) = (c.node(), c.node(), c.node());
        c.add(Elem::Source { p: vcc, n: gnd, volts: 5.0, ohms: 0.01 });
        c.add(Elem::Resistor { a: vcc, b: a, ohms: 220.0 });
        let led = c.add(Elem::Diode { a: gnd, k: a, is: led_is(2.0, 2.0, 5.0), n: 2.0, rs: 5.0 });
        c.solve(1e-3);
        near(c.current(led), 0.0, 1e-6);
    }

    #[test]
    fn rc_charges_to_63_percent_in_one_time_constant() {
        // 10 k and 10 uF: 100 ms.
        let mut c = Circuit::new();
        let (vcc, a, gnd) = (c.node(), c.node(), c.node());
        c.add(Elem::Source { p: vcc, n: gnd, volts: 5.0, ohms: 0.01 });
        c.add(Elem::Resistor { a: vcc, b: a, ohms: 10_000.0 });
        c.add(Elem::Capacitor { a, b: gnd, farads: 10e-6, v: 0.0 });
        for _ in 0..100 {
            c.solve(1e-3);
        }
        near((c.v(a) - c.v(gnd)) / 5.0, 0.632, 0.004);
    }

    #[test]
    fn mosfet_switches_a_load() {
        let mut c = Circuit::new();
        let (vcc, d, g, gnd) = (c.node(), c.node(), c.node(), c.node());
        c.add(Elem::Source { p: vcc, n: gnd, volts: 5.0, ohms: 0.05 });
        let load = c.add(Elem::Resistor { a: vcc, b: d, ohms: 10.0 });
        c.add(Elem::Nmos { d, g, s: gnd, vth: 1.5, ron: 0.05 });
        let drive = c.add(Elem::Source { p: g, n: gnd, volts: 0.0, ohms: 100.0 });
        c.solve(1e-3);
        near(c.current(load), 0.0, 1e-6);
        c.set_source(drive, 3.3, 100.0);
        c.solve(1e-3);
        assert!(c.converged);
        near(c.current(load), 0.495, 0.002);
    }

    #[test]
    fn bench_supply_holds_volts_then_amps() {
        let mut c = Circuit::new();
        let (p, a) = (c.node(), c.node());
        let s = c.add(Elem::Supply { p, n: 0, volts: 0.0, amps: 0.0, mode: Mode::Idle });
        let r = c.add(Elem::Resistor { a: p, b: 0, ohms: 100.0 });
        c.solve(1e-3);
        near(c.v(p), 0.0, 1e-6);
        c.set_supply(s, 5.0, 0.1);
        c.solve(1e-3);
        near(c.v(p), 5.0, 0.01);
        near(c.current(s), 0.05, 1e-4);
        c.set_ohms(r, 10.0);
        c.solve(1e-3);
        near(c.v(p), 1.0, 1e-3);
        near(c.current(s), 0.1, 1e-6);
        assert!(c.limiting(s));
        c.set_ohms(r, 1000.0);
        c.solve(1e-3);
        near(c.v(p), 5.0, 0.01);
        // An LED straight across it: the current limit keeps it alive.
        c.add(Elem::Diode { a: p, k: 0, is: led_is(1.95, 2.0, 6.0), n: 2.0, rs: 6.0 });
        c.set_supply(s, 5.0, 0.015);
        c.solve(1e-3);
        assert!(c.converged && c.limiting(s));
        near(c.v(p), 1.93, 0.1);
        // A stronger battery on the same rail: it gives nothing, and takes nothing.
        c.add(Elem::Source { p: a, n: 0, volts: 9.0, ohms: 0.1 });
        c.add(Elem::Resistor { a, b: p, ohms: 0.1 });
        c.solve(1e-3);
        near(c.current(s), 0.0, 1e-9);
    }

    #[test]
    fn separate_grounds_still_solve() {
        let mut c = Circuit::new();
        let (p1, n1, p2, n2) = (c.node(), c.node(), c.node(), c.node());
        c.add(Elem::Source { p: p1, n: n1, volts: 9.0, ohms: 1.0 });
        c.add(Elem::Source { p: p2, n: n2, volts: 3.7, ohms: 0.1 });
        c.add(Elem::Resistor { a: p2, b: n2, ohms: 37.0 });
        c.solve(1e-3);
        near(c.v(p1) - c.v(n1), 9.0, 1e-6);
        near(c.v(p2) - c.v(n2), 3.69, 1e-3);
    }
}
