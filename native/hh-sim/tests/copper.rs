//! Circuit boards: what touches, what is checked, what the factory makes of it, and the router.
use hh_sim::copper::*;
use std::collections::BTreeMap;

fn pin(net: i32, x: f64, y: f64) -> Pad {
    Pad { net, x, y, w: 1.7, h: 1.7, round: true, hole: 1.0 }
}

fn chip(net: i32, x: f64, y: f64) -> Pad {
    Pad { net, x, y, w: 1.0, h: 1.3, round: false, hole: 0.0 }
}

fn track(net: i32, layer: u8, from: (f64, f64), to: (f64, f64)) -> Track {
    Track { net, layer, x1: from.0, y1: from.1, x2: to.0, y2: to.1, w: 0.3 }
}

fn layout(pads: Vec<Pad>, tracks: Vec<Track>) -> Layout {
    Layout { w: 30.0, h: 20.0, pads, tracks, ..Default::default() }
}

#[test]
fn open_until_a_track_joins_them() {
    let mut l = layout(vec![pin(0, 5.0, 5.0), pin(0, 20.0, 5.0), pin(1, 5.0, 10.0), pin(1, 20.0, 10.0)], vec![]);
    assert_eq!(check(&l).open, [[0, 1], [2, 3]]);
    l.tracks.push(track(0, 0, (5.0, 5.0), (20.0, 5.0)));
    let r = check(&l);
    assert_eq!(r.open, [[2, 3]]);
    assert_eq!(r.faults, []);
    // A track that ends just short of the pad doesn't count.
    l.tracks.push(track(1, 1, (5.0, 10.0), (18.9, 10.0)));
    assert_eq!(check(&l).open, [[2, 3]]);
    l.tracks[1].x2 = 19.1;
    assert!(check(&l).open.is_empty());
}

#[test]
fn a_surface_pad_is_only_on_the_front() {
    let mut l = layout(vec![chip(0, 5.0, 5.0), chip(0, 20.0, 5.0)], vec![track(0, 1, (5.0, 5.0), (20.0, 5.0))]);
    assert_eq!(check(&l).open.len(), 1);
    l.vias = vec![Via { net: 0, x: 5.0, y: 5.0 }, Via { net: 0, x: 20.0, y: 5.0 }];
    assert!(check(&l).open.is_empty());
}

#[test]
fn faults_have_a_name_and_a_place() {
    let pads = vec![pin(0, 5.0, 5.0), pin(0, 20.0, 5.0), pin(1, 12.0, 6.3), pin(2, 12.0, 0.9), pin(3, 31.0, 10.0)];
    let l = layout(pads, vec![track(0, 0, (5.0, 5.0), (20.0, 5.0))]);
    let f = check(&l).faults;
    // 6.3 - 5.0 is 1.3 mm between the middles, 0.85 of it pad and 0.15 of it track.
    assert_eq!(f.iter().map(|f| (f.what, f.nets)).collect::<Vec<_>>(), [("edge", [2, 2]), ("outside", [3, 3])]);
    let mut close = l.clone();
    close.pads[2].y = 6.15;
    assert_eq!((check(&close).faults[0].what, check(&close).faults[0].nets), ("close", [0, 1]));
    assert!((check(&close).faults[0].at.0 - 12.0).abs() < 0.1);
    close.pads[2].y = 5.9;
    assert_eq!(check(&close).faults[0].what, "short");
    // On the other side of the board it is in nobody's way, but a pin goes through both.
    close.pads[2] = chip(1, 12.0, 5.5);
    close.tracks[0].layer = 1;
    assert!(check(&close).faults.iter().all(|f| f.nets != [0, 1]));
}

#[test]
fn the_factory_makes_what_was_drawn() {
    let pads = vec![pin(0, 5.0, 5.0), pin(0, 20.0, 5.0), pin(1, 12.0, 10.0), pin(2, 32.0, 10.0)];
    let mut l = layout(pads, vec![track(0, 0, (5.0, 5.0), (20.0, 5.0))]);
    assert_eq!(made(&l), [0, 0, 1, -1, 0]);
    // Too close a gap isn't etched, a wide enough one is.
    l.pads[2].y = 5.0 + 0.15 + 0.85 + 0.05;
    assert_eq!(made(&l), [0, 0, 0, -1, 0]);
    l.pads[2].y += 0.1;
    assert_eq!(made(&l), [0, 0, 1, -1, 0]);
    // A track that takes a short cut over the edge is cut in two there.
    l.tracks = vec![track(0, 0, (5.0, 5.0), (12.0, -3.0)), track(0, 0, (12.0, -3.0), (20.0, 5.0))];
    let m = made(&l);
    assert_ne!(m[0], m[1]);
}

#[test]
fn the_fill_joins_what_it_reaches() {
    let mut l = layout(vec![pin(0, 5.0, 10.0), pin(0, 25.0, 10.0), pin(1, 15.0, 3.0), pin(1, 15.0, 17.0)], vec![]);
    l.fill = Some(0);
    assert_eq!(check(&l).open, [[2, 3]]);
    assert_eq!(made(&l), [0, 0, 1, 2]);
    // A track on the back from edge to edge cuts it in two.
    l.tracks = vec![track(1, 1, (15.0, 0.4), (15.0, 19.6))];
    assert_eq!(check(&l).open, [[0, 1]]);
    let m = made(&l);
    assert_ne!(m[0], m[1]);
    l.tracks[0].layer = 0;
    assert!(check(&l).open.is_empty());
}

/// Routes, and expects a board without a fault.
fn routed(l: &Layout, wide: &BTreeMap<i32, f64>) -> Layout {
    let start = std::time::Instant::now();
    let r = route(l, wide);
    println!("{} tracks, {} vias, {} left, {} ms", r.tracks.len(), r.vias.len(), r.left, start.elapsed().as_millis());
    assert_eq!(r.left, 0);
    let mut out = l.clone();
    out.tracks.extend(r.tracks);
    out.vias.extend(r.vias);
    let c = check(&out);
    assert_eq!(c.faults, []);
    assert!(c.open.is_empty());
    out
}

#[test]
fn the_router_crosses_over_on_the_other_side() {
    let l = layout(vec![pin(0, 5.0, 5.0), pin(0, 25.0, 15.0), pin(1, 5.0, 15.0), pin(1, 25.0, 5.0)], vec![]);
    routed(&l, &BTreeMap::new());
    // Surface pads need vias for that.
    let l = layout(vec![chip(0, 5.0, 5.0), chip(0, 25.0, 15.0), chip(1, 5.0, 15.0), chip(1, 25.0, 5.0), chip(2, 15.0, 0.95), chip(2, 15.0, 19.05)], vec![]);
    assert!(!routed(&l, &BTreeMap::from([(0, 0.5)])).vias.is_empty());
}

#[test]
fn the_router_leaves_the_players_tracks_alone() {
    let mine = track(0, 0, (5.0, 5.0), (25.0, 5.0));
    let l = layout(vec![pin(0, 5.0, 5.0), pin(0, 25.0, 5.0), pin(1, 15.0, 2.0), pin(1, 15.0, 15.0)], vec![mine.clone()]);
    assert_eq!(routed(&l, &BTreeMap::new()).tracks[0], mine);
}

#[test]
fn the_router_says_when_there_is_no_way() {
    // A wall on both sides.
    let walls = vec![track(1, 0, (15.0, 0.5), (15.0, 19.5)), track(1, 1, (15.0, 0.5), (15.0, 19.5))];
    let r = route(&layout(vec![pin(0, 5.0, 10.0), pin(0, 25.0, 10.0)], walls), &BTreeMap::new());
    assert_eq!((r.left, r.tracks.len()), (1, 0));
}

/// The rocket logger with its parachute and GPS, packed onto 60 x 40 mm.
fn logger(fill: bool) -> Layout {
    let mut pads = Vec::new();
    let row = |pads: &mut Vec<Pad>, x: f64, y: f64, dx: f64, dy: f64, nets: &[i32]| {
        for (i, &n) in nets.iter().enumerate() {
            let free = 100 + pads.len() as i32;
            pads.push(pin(if n < 0 { free } else { n }, x + dx * i as f64, y + dy * i as f64));
        }
    };
    const P: f64 = 2.54;
    // 0 GND, 1 3V3, 2 battery, 3 SDA, 4 SCL, 5 servo, 6 GPS, 7 buzzer
    row(&mut pads, 5.08, 5.08, P, 0.0, &[2, 0, 1, 5, -1, -1, -1, -1]);
    row(&mut pads, 5.08, 5.08 + 6.0 * P, P, 0.0, &[7, 3, 4, -1, -1, -1, 6, -1]);
    row(&mut pads, 30.48, 7.62, P, 0.0, &[1, 0, 4, 3, 1, 0]);
    row(&mut pads, 30.48, 15.24, P, 0.0, &[1, 0, 4, 3, -1, -1, 0, -1]);
    row(&mut pads, 5.08, 33.02, P, 0.0, &[2, 0]);
    row(&mut pads, 15.24, 33.02, P, 0.0, &[0, 2, 5]);
    row(&mut pads, 30.48, 33.02, P, 0.0, &[1, -1, 6, 0]);
    row(&mut pads, 45.72, 33.02, 3.0 * P, 0.0, &[7, 0]);
    Layout { w: 60.0, h: 40.0, pads, fill: fill.then_some(0), ..Default::default() }
}

/// The fill joins both pads of net 0 at first. Then net 1 has to go down the whole back, because
/// walls on the front are in its way, and that cuts the fill in two.
#[test]
fn the_router_comes_back_to_what_it_cut_off_from_the_fill() {
    let walls = [2.6, 4.1, 5.6, 7.1, 8.6, 11.4, 12.9, 14.4, 15.9, 17.4].map(|y| track(2, 0, (0.8, y), (29.2, y)));
    let mut l = layout(vec![pin(0, 5.0, 10.0), pin(0, 25.0, 10.0), pin(1, 15.0, 1.2), pin(1, 15.0, 18.8)], walls.to_vec());
    l.fill = Some(0);
    assert_eq!(check(&l).open, [[2, 3]]);
    routed(&l, &BTreeMap::new());
}

#[test]
fn the_router_manages_a_whole_logger() {
    let wide = BTreeMap::from([(0, 0.5), (1, 0.5), (2, 0.5)]);
    routed(&logger(false), &wide);
    let filled = routed(&logger(true), &wide);
    // And the factory joins exactly what belongs together.
    let m = made(&filled);
    for (i, a) in filled.pads.iter().enumerate() {
        for (j, b) in filled.pads.iter().enumerate() {
            assert_eq!(m[i] == m[j], a.net == b.net, "pads {i} and {j}");
        }
    }
}

#[test]
fn the_router_manages_random_boards() {
    let mut seed = 7u64;
    let mut dice = |n: u64| {
        seed = seed.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        (seed >> 33) % n
    };
    for _ in 0..12 {
        let mut l = Layout { w: 50.8, h: 50.8, fill: Some(0), ..Default::default() };
        // Pins of random nets on a coarse grid.
        for y in 1..10 {
            for x in 1..10 {
                if dice(2) == 0 {
                    l.pads.push(pin(dice(14) as i32, x as f64 * 5.08, y as f64 * 5.08));
                }
            }
        }
        routed(&l, &BTreeMap::new());
    }
}

/// A sensor with eight pads 0.65 mm apart, a transistor, and small resistors, on a board that is
/// hardly larger than they are.
#[test]
fn the_router_gets_in_between_small_pads() {
    let mut l = Layout { w: 24.0, h: 16.0, fill: Some(1), ..Default::default() };
    let (x, y) = (6.35, 7.62);
    let small = |net, dx: f64, dy: f64| Pad { net, x: x + dx, y: y + dy, w: 0.35, h: 0.5, round: false, hole: 0.0 };
    for (i, net) in [1, 0, 2, 3].into_iter().enumerate() {
        l.pads.push(small(net, -0.975 + 0.65 * i as f64, 1.0));
    }
    for (i, net) in [0, 1, 0, 1].into_iter().enumerate() {
        l.pads.push(small(net, -0.975 + 0.65 * i as f64, -1.0));
    }
    for (i, net) in [2, 3].into_iter().enumerate() {
        let at = 3.81 + 5.08 * i as f64;
        l.pads.push(chip(net, 13.97 - 0.95, at));
        l.pads.push(chip(0, 13.97 + 0.95, at));
    }
    for net in 0..4 {
        l.pads.push(pin(net, 21.59, 3.81 + 2.54 * net as f64));
    }
    let done = routed(&l, &BTreeMap::from([(0, 0.5), (1, 0.5)]));
    assert_eq!(check(&done).open, [] as [[usize; 2]; 0]);
    assert_eq!(check(&done).faults, []);
}
