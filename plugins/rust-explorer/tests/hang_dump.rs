//! `rust-explorer --dump-hang`: the desktop's watchdog has its minidump written by a second process. Written by the
//! desktop itself it could freeze it for good, whenever a suspended thread held the heap or loader lock (#3356).
use std::{
    process::Command,
    sync::{Arc, atomic::{AtomicBool, AtomicU64, Ordering::Relaxed}},
    thread,
    time::{Duration, Instant},
};

#[test]
fn a_dump_of_a_process_busy_on_its_heap_leaves_it_running() {
    let (stop, turns) = (Arc::new(AtomicBool::new(false)), Arc::new(AtomicU64::new(0)));
    let busy = {
        let (stop, turns) = (stop.clone(), turns.clone());
        thread::spawn(move || while !stop.load(Relaxed) {
            std::hint::black_box(Vec::<u8>::with_capacity(40_000 + (turns.fetch_add(1, Relaxed) % 64) as usize * 1000));
        })
    };
    let file = std::env::temp_dir().join(format!("rx-hang-dump-{}.dmp", std::process::id()));
    for _ in 0..5 {
        let mut helper = Command::new(env!("CARGO_BIN_EXE_rust-explorer")).arg("--dump-hang").arg(std::process::id().to_string()).arg(&file).spawn().unwrap();
        let began = Instant::now();
        let status = loop {
            if let Some(s) = helper.try_wait().unwrap() { break s; }
            if began.elapsed() > Duration::from_secs(30) { let _ = helper.kill(); panic!("the dump helper hangs"); }
            thread::sleep(Duration::from_millis(20));
        };
        assert!(status.success(), "{status}");
        assert!(std::fs::read(&file).unwrap().starts_with(b"MDMP"));
        let before = turns.load(Relaxed);
        thread::sleep(Duration::from_millis(200));
        assert!(turns.load(Relaxed) > before, "the dumped process no longer runs");
    }
    stop.store(true, Relaxed);
    busy.join().unwrap();
    let _ = std::fs::remove_file(file);
}

#[test]
fn a_dump_request_without_a_process_fails_instead_of_opening_a_window() {
    let code = |args: &[&str]| Command::new(env!("CARGO_BIN_EXE_rust-explorer")).args(args).status().unwrap().code();
    assert_eq!(code(&["--dump-hang"]), Some(2));
    assert_eq!(code(&["--dump-hang", "0", "unused.dmp"]), Some(1));
}
