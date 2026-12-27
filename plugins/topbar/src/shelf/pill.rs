//! The pill a hidden floating dock leaves at the bottom of the screen (the setting): the notch's icons and words in
//! the bar's own colours, wide enough to be found without looking for it; or only a sliver with the time. Oxid's glass
//! notch is `render`.
use super::*;
use crate::paint::frame_buffer;

/// Logical px: the height, the air at both ends and the least width; with the apps, and as a sliver.
const FULL: (i32, i32, i32) = (26, 16, 320);
const SLIVER: (i32, i32, i32) = (16, 9, 48);
const BELOW: i32 = 4; // between it and the screen's edge; the pointer there is on it all the same

/// Only the time is left (the setting's second choice).
pub(super) fn sliver() -> bool {
    opt(Opt::HidePill) == 2
}

/// The width of the pill and where its words start: the icons keep to its left end, the words to its right one.
fn place(pad: i32, icons: i32, between: i32, words: i32, min: i32) -> (i32, i32) {
    let w = (2 * pad + icons + between + words).max(min);
    (w, w - pad - words)
}

pub(super) unsafe fn render(key: isize, apps: &[(HICON, bool)], words: &[(String, u32)], font: HFONT) {
    let screen = GetDC(null_mut());
    if screen.is_null() {
        return;
    }
    let (height, pad, min) = if sliver() { SLIVER } else { FULL };
    let widths = word_widths(screen, font, words);
    let tw = widths.iter().sum::<i32>() + (words.len() as i32 - 1).max(0) * sc(WORD_GAP);
    let n = apps.len() as i32;
    let icons = n * sc(ICON) + (n - 1).max(0) * sc(GAP);
    let (w, words_x) = place(sc(pad), icons, if n > 0 { sc(pad) } else { 0 }, tw, sc(min));
    let (h, vis) = (sc(height + BELOW), sc(height));
    let (dc, bits) = st(key, |s| frame_buffer(&s.outer, screen, w, h, true));
    ReleaseDC(null_mut(), screen);
    if bits.is_null() {
        return;
    }
    let px = std::slice::from_raw_parts_mut(bits, (w * h) as usize);
    let shape = |inset: i32, argb: u32| {
        let (x, d) = (inset as f32, (vis - 2 * inset) as f32);
        island::gp_rounded(dc, x, x, (w - 2 * inset) as f32, d, d, false, argb);
    };
    // the shape's smooth edge first, as coverage
    px.fill(0);
    shape(0, 0xFFFF_FFFF);
    let mask: Vec<u8> = px.iter().map(|p| (p >> 8 & 255) as u8).collect();

    let p = pal();
    let argb = |c: u32| 0xFF00_0000 | (c & 255) << 16 | (c & 0xFF00) | (c >> 16 & 255);
    px.fill(argb(p.line));
    shape(sc(1).max(1), argb(p.bg));
    SetBkMode(dc, TRANSPARENT as i32);
    winrust_common::dwrite::begin_text_frame(dc, w, h);
    let (mut x, top) = (sc(pad), (vis - sc(ICON)) / 2 - sc(1));
    for (ic, front) in apps {
        if !ic.is_null() {
            mac::draw_icon(dc, *ic, x as f32, top as f32, sc(ICON) as f32, 0.0);
        }
        if *front {
            let (d, y) = (sc(3).max(2), top + sc(ICON) + sc(1));
            let left = x + (sc(ICON) - d) / 2;
            island::gp_rounded(dc, left as f32, y as f32, d as f32, d as f32, d as f32, false, argb(p.accent));
        }
        x += sc(ICON) + sc(GAP);
    }
    let old = SelectObject(dc, font);
    let mut x = words_x;
    for ((word, colour), wd) in words.iter().zip(&widths) {
        text(dc, word, RECT { left: x, top: 0, right: w, bottom: vis }, *colour, DT_LEFT);
        x += wd + sc(WORD_GAP);
    }
    SelectObject(dc, old);
    winrust_common::dwrite::finish_text_frame();

    // premultiplied, as see-through as the bar is
    let see = i18n::style::bar_opacity().max(40) as u32;
    for (p, &c) in px.iter_mut().zip(&mask) {
        let a = c as u32 * see / 100;
        *p = a << 24 | ((*p >> 16 & 255) * a / 255) << 16 | ((*p >> 8 & 255) * a / 255) << 8 | ((*p & 255) * a / 255);
    }
    st(key, |s| (s.dc, s.bits, s.w, s.h) = (dc, bits, w, h));
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_pill_is_wide_with_no_app_and_grows_with_many() {
        assert_eq!(place(16, 0, 16, 40, 320), (320, 264));
        let (w, words) = place(16, 400, 16, 40, 320);
        assert_eq!((w, words), (488, 432));
        assert!(words >= 16 + 400 + 16); // the words stay clear of the last icon
    }

    #[test]
    fn the_sliver_is_as_wide_as_the_time() {
        let (h, pad, min) = SLIVER;
        assert_eq!(place(pad, 0, 0, 46, min), (64, 9)); // the same air on both sides
        assert!(h < FULL.0 && min < FULL.2);
    }
}
