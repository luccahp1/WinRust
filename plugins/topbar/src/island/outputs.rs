//! The sound outputs under the open island: the pointer on its output button unfolds them, a click on one switches to it.
use super::*;
use winrust_common::audio;

const ROW: i32 = 28; // logical px, like the rest of the island
const PAD: i32 = 8; // under the last row, and at both ends of each

struct Out {
    id: String,
    label: String,
    on: bool,
}

thread_local! {
    static LIST: RefCell<Vec<Out>> = const { RefCell::new(Vec::new()) };
    static UNFOLDED: Cell<bool> = const { Cell::new(false) };
}

fn load() {
    UNFOLDED.set(true); // a quick click can come before the pointer is looked at
    let devices = audio::devices(false);
    let labels = crate::fly::output_labels(&devices);
    LIST.set(devices.into_iter().zip(labels).map(|(d, label)| Out { id: d.id, label, on: d.default }).collect());
    ST.with_borrow_mut(|s| s.dirty = true);
}

/// Called on every look at the pointer. The list stays until the island closes: the way from the button to a row
/// may cross another button.
pub(super) fn follow(hot: Option<Btn>, open: bool) {
    if !open {
        if UNFOLDED.replace(false) {
            LIST.take();
        }
    } else if hot == Some(Btn::Output) && !UNFOLDED.get() {
        load();
    }
}

/// What the list adds to the open island's height, logical px.
pub(super) fn height() -> f32 {
    list_height(LIST.with_borrow(Vec::len))
}

fn list_height(n: usize) -> f32 {
    if n == 0 { 0.0 } else { (n as i32 * ROW + PAD) as f32 }
}

/// The part of an open island `h` px tall that is not the list: its buttons stay put while the list unfolds and folds.
pub(super) fn body(h: i32, has_media: bool) -> i32 {
    h.min(sc(dims(Size::Expanded, false, has_media).1 as i32))
}

/// The rows of the list, in window px, under the `body`.
pub(super) fn rows(w: i32, body: i32) -> Vec<(RECT, Btn)> {
    rows_of(w, body, LIST.with_borrow(Vec::len))
}

fn rows_of(w: i32, body: i32, n: usize) -> Vec<(RECT, Btn)> {
    (0..n).map(|i| {
        let y = |i: usize| body + sc(ROW * i as i32);
        (RECT { left: sc(PAD), top: y(i), right: w - sc(PAD), bottom: y(i + 1) }, Btn::Device(i))
    }).collect()
}

pub(super) unsafe fn draw(dc: HDC, w: i32, h: i32, body: i32, hot: Option<Btn>, fonts: &Fonts, c: card::Colors) {
    LIST.with_borrow(|list| {
        for ((r, b), out) in rows_of(w, body, list.len()).into_iter().zip(list) {
            if r.bottom > h {
                break; // still unfolding
            }
            if hot == Some(b) {
                round_fill(dc, r, mix(c.bg, c.white, 0.16), (r.bottom - r.top) as f32);
            }
            if out.on {
                SelectObject(dc, fonts.glyph);
                text(dc, "\u{E73E}", RECT { right: r.left + sc(28), ..r }, c.accent, DT_CENTER);
            }
            SelectObject(dc, fonts.small);
            text(dc, &out.label, RECT { left: r.left + sc(30), right: r.right - sc(10), ..r }, if out.on || hot == Some(b) { c.white } else { c.dim }, DT_LEFT);
        }
    });
}

/// The sound goes to the output in row `i`; the list is read again, so its mark says what Windows really did.
pub(super) fn pick(i: usize) {
    if let Some(id) = LIST.with_borrow(|l| l.get(i).filter(|o| !o.on).map(|o| o.id.clone())) {
        audio::set_default(&id);
        load();
    }
}

/// The sound goes to the next output in the list (with two of them: to the other one).
pub(super) fn next() {
    let d = audio::devices(false);
    if d.len() > 1 {
        let cur = d.iter().position(|x| x.default).unwrap_or(0);
        audio::set_default(&d[(cur + 1) % d.len()].id);
    }
    load();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rows_fill_the_height_the_list_asks_for_and_stay_clear_of_the_buttons() {
        for (size, has_media) in [(EXPANDED, true), (EXPANDED_IDLE, false)] {
            let (w, open) = (sc(size.0 as i32), sc(size.1 as i32));
            for n in [1, 2, 9] {
                let h = open + sc(list_height(n) as i32);
                let body = body(h, has_media);
                assert_eq!(body, open);
                let rows = rows_of(w, body, n);
                assert_eq!(rows.len(), n);
                assert!(rows.iter().all(|(r, _)| r.left >= 0 && r.right <= w && r.left < r.right && r.bottom <= h));
                assert!(rows.windows(2).all(|p| p[0].0.bottom <= p[1].0.top));
                let lowest = buttons(w, body, has_media, true, sc(140)).iter().map(|(r, _)| r.bottom).max().unwrap();
                assert!(lowest <= rows[0].0.top);
            }
        }
    }

    #[test]
    fn without_outputs_the_island_keeps_its_height() {
        assert_eq!(list_height(0), 0.0);
        assert!(rows_of(300, 100, 0).is_empty());
    }

    #[test]
    fn the_buttons_follow_an_island_that_is_still_growing() {
        assert_eq!(body(sc(40), true), sc(40));
    }
}
