use std::path::{Path, PathBuf};
use std::sync::mpsc::{self, Receiver};

#[cfg(not(target_os = "macos"))]
use std::process::Command;
#[cfg(not(target_os = "macos"))]
use std::thread;

#[derive(Debug, Clone)]
pub enum DialogResult {
    SavePath(Option<PathBuf>),
    OpenPath(Option<PathBuf>),
    /// Neither zenity nor kdialog is installed; trigger built-in inline path prompt.
    /// Unused on macOS (native `rfd` dialogs are always available) but kept so the
    /// existing inline path-prompt fallback in `app.rs` still compiles everywhere.
    #[cfg_attr(target_os = "macos", allow(dead_code))]
    Unavailable { is_save: bool },
}

/// Spawn a native file save dialog.
///
/// On macOS the system panel (`rfd` / NSSavePanel) is shown on the calling
/// (UI) thread because AppKit dialogs must run there. On Linux a background
/// thread runs `zenity` or `kdialog`.
pub fn spawn_save_dialog(initial_path: Option<&Path>) -> Receiver<DialogResult> {
    let initial = initial_path.map(|p| p.to_path_buf());
    let (tx, rx) = mpsc::channel();

    #[cfg(target_os = "macos")]
    {
        let _ = tx.send(macos_save_dialog(initial.as_deref()));
    }

    #[cfg(not(target_os = "macos"))]
    {
        thread::spawn(move || {
            let res = run_save_dialog(initial.as_deref());
            let _ = tx.send(res);
        });
    }

    rx
}

/// Spawn a native file open dialog. See [`spawn_save_dialog`] for platform notes.
pub fn spawn_open_dialog(initial_dir: Option<&Path>) -> Receiver<DialogResult> {
    let initial = initial_dir.map(|p| p.to_path_buf());
    let (tx, rx) = mpsc::channel();

    #[cfg(target_os = "macos")]
    {
        let _ = tx.send(macos_open_dialog(initial.as_deref()));
    }

    #[cfg(not(target_os = "macos"))]
    {
        thread::spawn(move || {
            let res = run_open_dialog(initial.as_deref());
            let _ = tx.send(res);
        });
    }

    rx
}

#[cfg(target_os = "macos")]
fn macos_save_dialog(initial_path: Option<&Path>) -> DialogResult {
    let mut dialog = rfd::FileDialog::new().set_title("LZ Editor - 名前を付けて保存");
    if let Some(p) = initial_path {
        if let Some(parent) = p.parent() {
            if parent.exists() {
                dialog = dialog.set_directory(parent);
            }
        }
        if let Some(name) = p.file_name() {
            dialog = dialog.set_file_name(name.to_string_lossy());
        }
    } else if let Ok(cwd) = std::env::current_dir() {
        dialog = dialog.set_directory(&cwd).set_file_name("untitled.txt");
    } else {
        dialog = dialog.set_file_name("untitled.txt");
    }
    // None means the user cancelled the panel.
    DialogResult::SavePath(dialog.save_file())
}

#[cfg(target_os = "macos")]
fn macos_open_dialog(initial_dir: Option<&Path>) -> DialogResult {
    let mut dialog = rfd::FileDialog::new().set_title("LZ Editor - ファイルを開く");
    if let Some(dir) = initial_dir {
        if dir.exists() {
            dialog = dialog.set_directory(dir);
        }
    }
    DialogResult::OpenPath(dialog.pick_file())
}

#[cfg(not(target_os = "macos"))]
fn run_save_dialog(initial_path: Option<&Path>) -> DialogResult {
    let mut cmd = Command::new("zenity");
    cmd.args([
        "--file-selection",
        "--save",
        "--confirm-overwrite",
        "--title=LZ Editor - 名前を付けて保存",
    ]);
    if let Some(p) = initial_path {
        cmd.arg(format!("--filename={}", p.display()));
    } else if let Ok(cwd) = std::env::current_dir() {
        cmd.arg(format!("--filename={}/untitled.txt", cwd.display()));
    }

    if let Ok(output) = cmd.output() {
        if output.status.success() {
            let s = String::from_utf8_lossy(&output.stdout).trim().to_string();
            return DialogResult::SavePath(if s.is_empty() { None } else { Some(PathBuf::from(s)) });
        } else {
            return DialogResult::SavePath(None);
        }
    }

    // Fallback: kdialog
    let mut kcmd = Command::new("kdialog");
    kcmd.args(["--getsavefilename"]);
    if let Some(p) = initial_path {
        kcmd.arg(p);
    } else {
        kcmd.arg(".");
    }
    if let Ok(output) = kcmd.output() {
        if output.status.success() {
            let s = String::from_utf8_lossy(&output.stdout).trim().to_string();
            return DialogResult::SavePath(if s.is_empty() { None } else { Some(PathBuf::from(s)) });
        } else {
            return DialogResult::SavePath(None);
        }
    }

    DialogResult::Unavailable { is_save: true }
}

#[cfg(not(target_os = "macos"))]
fn run_open_dialog(initial_dir: Option<&Path>) -> DialogResult {
    let mut cmd = Command::new("zenity");
    cmd.args([
        "--file-selection",
        "--title=LZ Editor - ファイルを開く",
    ]);
    if let Some(p) = initial_dir {
        cmd.arg(format!("--filename={}/", p.display()));
    }

    if let Ok(output) = cmd.output() {
        if output.status.success() {
            let s = String::from_utf8_lossy(&output.stdout).trim().to_string();
            return DialogResult::OpenPath(if s.is_empty() { None } else { Some(PathBuf::from(s)) });
        } else {
            return DialogResult::OpenPath(None);
        }
    }

    let mut kcmd = Command::new("kdialog");
    kcmd.args(["--getopenfilename"]);
    if let Some(p) = initial_dir {
        kcmd.arg(p);
    } else {
        kcmd.arg(".");
    }
    if let Ok(output) = kcmd.output() {
        if output.status.success() {
            let s = String::from_utf8_lossy(&output.stdout).trim().to_string();
            return DialogResult::OpenPath(if s.is_empty() { None } else { Some(PathBuf::from(s)) });
        } else {
            return DialogResult::OpenPath(None);
        }
    }

    DialogResult::Unavailable { is_save: false }
}
