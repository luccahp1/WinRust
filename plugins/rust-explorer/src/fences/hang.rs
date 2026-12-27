//! The desktop's hang watchdog, and the short-lived copy of the exe that writes its minidumps.

use super::{PROBE_DONE, WM_PROBE, trace};
use crate::w;
use std::{env, path::{Path, PathBuf}, process::Command, sync::atomic::Ordering::Relaxed, time::Duration};
use windows_sys::Win32::UI::WindowsAndMessaging::PostMessageW;

/// `rust-explorer --dump-hang <pid> <file>`: writes a minidump of the process and ends.
const DUMP_ARG: &str = "--dump-hang";

/// The UI-thread hang watchdog: posts a probe to the chrome every 500 ms; if the chrome does not answer within 1.5 s
/// the UI thread is stuck. The watchdog thread is independent of the UI thread, so it survives the hang and has a
/// minidump (stacks + modules) of the whole process written once per hang, for post-mortem analysis.
/// The dump comes from another process: `MiniDumpWriteDump` suspends every other thread of its target, and on our own
/// process it then waited for ever for the heap or loader lock a suspended thread held. A start that was only slow
/// left a hidden, frozen desktop that way (#3356).
pub(crate) fn start_hang_watchdog(chrome: isize) {
    std::thread::spawn(move || {
        let mut dumped = 0usize;
        loop {
            std::thread::sleep(Duration::from_millis(500));
            PROBE_DONE.store(false, Relaxed);
            unsafe { PostMessageW(chrome as _, WM_PROBE, 0, 0) };
            let mut hung = true;
            for _ in 0..6 {
                std::thread::sleep(Duration::from_millis(250));
                if PROBE_DONE.swap(false, Relaxed) { hung = false; break; }
            }
            if !hung { continue; }
            trace(&format!("UI THREAD UNRESPONSIVE >1.5s (probe #{})", dumped + 1));
            if dumped >= 3 { continue; } // three dumps per instance are plenty
            dumped += 1;
            let Some(dir) = env::var_os("APPDATA") else { continue };
            let path = PathBuf::from(dir).join(format!(r"WinRust\selfhang-{dumped}.dmp"));
            let done = env::current_exe().and_then(|exe| Command::new(exe).arg(DUMP_ARG).arg(std::process::id().to_string()).arg(&path).status());
            match done {
                Ok(s) => trace(&format!("minidump ok={} -> {}", s.success() as u8, path.display())),
                Err(e) => trace(&format!("minidump helper did not start: {e}")),
            }
        }
    });
}

/// Does the work of `--dump-hang` when the command line asks for it; the exit code says whether the dump was written.
pub(crate) fn run_dump_helper() -> Option<i32> {
    let mut args = env::args_os().skip(1);
    if args.next()? != DUMP_ARG { return None; }
    let (Some(pid), Some(path)) = (args.next().and_then(|p| p.to_str()?.parse().ok()), args.next()) else { return Some(2) };
    Some(match write_dump(pid, Path::new(&path)) { Ok(()) => 0, Err(_) => 1 })
}

fn write_dump(pid: u32, path: &Path) -> windows::core::Result<()> {
    use windows::{
        Win32::{
            Foundation::{CloseHandle, HANDLE},
            Storage::FileSystem::{CREATE_ALWAYS, CreateFileW, FILE_FLAG_WRITE_THROUGH, FILE_SHARE_READ},
            System::Diagnostics::Debug::{MINIDUMP_TYPE, MiniDumpWriteDump},
        },
        core::PCWSTR,
    };
    use windows_sys::Win32::System::Threading::{OpenProcess, PROCESS_DUP_HANDLE, PROCESS_QUERY_INFORMATION, PROCESS_VM_READ};
    unsafe {
        let process = HANDLE(OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_VM_READ | PROCESS_DUP_HANDLE, 0, pid));
        if process.is_invalid() { return Err(windows::core::Error::from_thread()); }
        let dump = CreateFileW(PCWSTR(w(&path.to_string_lossy()).as_ptr()), 0x4000_0000, FILE_SHARE_READ, None, CREATE_ALWAYS, FILE_FLAG_WRITE_THROUGH, None)
            .and_then(|file| {
                let r = MiniDumpWriteDump(process, pid, file, MINIDUMP_TYPE(0), None, None, None);
                let _ = CloseHandle(file);
                r
            });
        let _ = CloseHandle(process);
        dump
    }
}
